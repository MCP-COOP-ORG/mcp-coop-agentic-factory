// ABOUTME: EngineRuntime/Execution/Permissions/CommandPermissionExecutionGate.swift
// ROLE: Единый локальный гейт разрешений shell-команд (Sticky Read-Only, AST-анализ, 4 режима разрешений, [DEC] и эскалация).
// BOUNDARIES: Запрещены мутации определений инструментов (100% инвариантность серверного KV-кеша), исполнение процессов и UI.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
package import EngineSandbox
package import Foundation

/// Контракт локального рантайм-перехватчика разрешений для инструмента `run_command`.
package protocol CommandPermissionGating: Sendable {
    func evaluate(
        commandLine: String,
        workingDirectoryURL: URL?,
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision
}

/// Единый координатор проверки безопасности shell-команды перед передачей в `SandboxExecuting`.
package struct CommandPermissionExecutionGate: CommandPermissionGating, Sendable {
    private enum GateMessages {
        static let stickyReadOnlyDeniedPrefix = "Command blocked by active Sticky Read-Only Mode (/plan or /grill-me): non-read-only shell operations are prohibited ("
        static let stickyReadOnlyDeniedSuffix = ")."
        static let stickyReadOnlyDefaultDetail = "mutating or networked command"
        static let requestReviewReason = "Request Review mode requires explicit approval before running every terminal command."
        static let safeCommandConfirmationReason = "Command requires explicit user confirmation."
        static let userDeniedReasonPrefix = "User denied execution of terminal command: "
        static let missingEscalationHandlerReason = "Command requires user confirmation, but interactive escalation is unavailable."
        static let classifierBlockedPrefix = "Blocked by [DEC] command safety audit: "
        static let reasonJoinSeparator = "; "
    }

    package typealias PermissionModeProvider = @Sendable () async -> AgentLocalPermissionMode
    package typealias DecisionChainProvider = @Sendable (AgentActorTag) async -> [LLMModelDescriptor]
    package typealias StickyReadOnlyChecker = @Sendable (AgentActorTag) async -> Bool
    package typealias EscalationHandler = @Sendable (MCPUserEscalationRequest) async -> AgentEscalationResolution
    package typealias InterventionLogger = @Sendable (AgentRuntimeLogRecord) async -> Void

    private let riskAnalyzer: any ShellCommandRiskAnalyzing
    private let safetyClassifier: any CommandSafetyClassifying?
    private let permissionModeProvider: PermissionModeProvider?
    private let decisionChainProvider: DecisionChainProvider?
    private let stickyReadOnlyChecker: StickyReadOnlyChecker?
    private let homeDirectoryURL: URL
    private let escalationHandler: EscalationHandler?
    private let interventionLogger: InterventionLogger?

    package init(
        riskAnalyzer: any ShellCommandRiskAnalyzing = ShellCommandRiskAnalyzer(),
        safetyClassifier: any CommandSafetyClassifying? = nil,
        permissionModeProvider: PermissionModeProvider? = nil,
        decisionChainProvider: DecisionChainProvider? = nil,
        stickyReadOnlyChecker: StickyReadOnlyChecker? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        escalationHandler: EscalationHandler? = nil,
        interventionLogger: InterventionLogger? = nil
    ) {
        self.riskAnalyzer = riskAnalyzer
        self.safetyClassifier = safetyClassifier
        self.permissionModeProvider = permissionModeProvider
        self.decisionChainProvider = decisionChainProvider
        self.stickyReadOnlyChecker = stickyReadOnlyChecker
        self.homeDirectoryURL = homeDirectoryURL
        self.escalationHandler = escalationHandler
        self.interventionLogger = interventionLogger
    }

    package func evaluate(
        commandLine: String,
        workingDirectoryURL: URL?,
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision {
        let assessment = riskAnalyzer.analyze(
            commandLine: commandLine,
            workspaceRootURL: context.workspaceAuthority.rootDirectoryURL,
            workingDirectoryURL: workingDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )

        let isStickyReadOnly: Bool = if context.blocksMutatingTools {
            true
        } else {
            await stickyReadOnlyChecker?(context.actorTag) ?? false
        }
        if isStickyReadOnly, assessment != .safeReadOrTest {
            let detail = Self.reasonsList(from: assessment).joined(separator: GateMessages.reasonJoinSeparator)
            let effectiveDetail = detail.isEmpty ? GateMessages.stickyReadOnlyDefaultDetail : detail
            return .deny(
                reason: "\(GateMessages.stickyReadOnlyDeniedPrefix)\(effectiveDetail)\(GateMessages.stickyReadOnlyDeniedSuffix)"
            )
        }

        let effectiveMode = await permissionModeProvider?() ?? context.localPermissionMode
        return await evaluatePermissionMode(
            effectiveMode,
            assessment: assessment,
            commandLine: commandLine,
            context: context
        )
    }

    private func evaluatePermissionMode(
        _ effectiveMode: AgentLocalPermissionMode,
        assessment: ShellCommandRiskAssessment,
        commandLine: String,
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision {
        switch effectiveMode {
        case .requestReview:
            var reasons = Self.reasonsList(from: assessment)
            if reasons.isEmpty {
                reasons = [GateMessages.requestReviewReason]
            }
            return await requestUserConfirmation(commandLine: commandLine, reasons: reasons, actorTag: context.actorTag)

        case .defaultMode:
            switch assessment {
            case .safeReadOrTest:
                return .allow
            case let .ambiguousMutationOrNetwork(reasons),
                 let .criticalDestructive(reasons):
                return await requestUserConfirmation(
                    commandLine: commandLine,
                    reasons: reasons,
                    actorTag: context.actorTag
                )
            }

        case .autoApprove:
            switch assessment {
            case .safeReadOrTest:
                return .allow
            case let .criticalDestructive(reasons):
                return await requestUserConfirmation(
                    commandLine: commandLine,
                    reasons: reasons,
                    actorTag: context.actorTag
                )
            case let .ambiguousMutationOrNetwork(staticReasons):
                return await evaluateAmbiguousInAutoMode(
                    commandLine: commandLine,
                    staticReasons: staticReasons,
                    context: context
                )
            }

        case .turbo:
            switch assessment {
            case .safeReadOrTest, .ambiguousMutationOrNetwork:
                return .allow
            case let .criticalDestructive(reasons):
                return await requestUserConfirmation(
                    commandLine: commandLine,
                    reasons: reasons,
                    actorTag: context.actorTag
                )
            }
        }
    }

    private func evaluateAmbiguousInAutoMode(
        commandLine: String,
        staticReasons: [String],
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision {
        guard let safetyClassifier else {
            return await requestUserConfirmation(
                commandLine: commandLine,
                reasons: staticReasons,
                actorTag: context.actorTag
            )
        }

        let decisionChain = await decisionChainProvider?(context.actorTag) ?? []
        let verdict = await safetyClassifier.classify(
            userGoalSummary: context.userGoalSummary,
            candidateCommand: commandLine,
            workspaceRootPath: context.workspaceAuthority.rootDirectoryURL.standardizedFileURL.path,
            decisionChain: decisionChain
        )

        switch verdict {
        case .allow:
            return .allow
        case let .ask(classifierReason):
            var combinedReasons = staticReasons
            if !classifierReason.isEmpty, !combinedReasons.contains(classifierReason) {
                combinedReasons.append(classifierReason)
            }
            return await requestUserConfirmation(
                commandLine: commandLine,
                reasons: combinedReasons,
                actorTag: context.actorTag
            )
        case let .block(classifierReason):
            let reason = "\(GateMessages.classifierBlockedPrefix)\(classifierReason)"
            if let interventionLogger {
                let record = AgentActivityLogger().makeApprovalDeniedRecord(
                    actorTag: context.actorTag,
                    commandLine: commandLine,
                    reason: reason
                )
                await interventionLogger(record)
            }
            return .deny(reason: reason)
        }
    }

    private func requestUserConfirmation(
        commandLine: String,
        reasons: [String],
        actorTag: AgentActorTag
    ) async -> CommandPermissionGateDecision {
        guard let escalationHandler else {
            return .deny(reason: GateMessages.missingEscalationHandlerReason)
        }

        let normalizedReasons = reasons.isEmpty ? [GateMessages.safeCommandConfirmationReason] : reasons
        if let interventionLogger {
            let record = AgentActivityLogger().makeApprovalRequiredRecord(
                actorTag: actorTag,
                commandLine: commandLine,
                reasons: normalizedReasons
            )
            await interventionLogger(record)
        }
        let request = MCPUserEscalationRequest(
            serverID: LocalPermissionTokens.shellEscalationServerID,
            serverTitle: LocalPermissionTokens.shellEscalationTitle,
            kind: .shellCommandConfirmation(
                commandLine: commandLine,
                reasons: normalizedReasons
            )
        )

        let resolution = await escalationHandler(request)
        if resolution.isApproved {
            return .allow
        }
        let deniedReason = "\(GateMessages.userDeniedReasonPrefix)\(commandLine)"
        if let interventionLogger {
            let record = AgentActivityLogger().makeApprovalDeniedRecord(
                actorTag: actorTag,
                commandLine: commandLine,
                reason: deniedReason
            )
            await interventionLogger(record)
        }
        return .deny(reason: deniedReason)
    }

    private static func reasonsList(from assessment: ShellCommandRiskAssessment) -> [String] {
        switch assessment {
        case .safeReadOrTest:
            []
        case let .ambiguousMutationOrNetwork(reasons),
             let .criticalDestructive(reasons):
            reasons
        }
    }
}

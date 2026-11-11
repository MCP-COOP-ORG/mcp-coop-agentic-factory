//
//  CommandPermissionExecutionGate.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Permissions
//  Единый локальный гейт исполнения shell-команд, композирующий приоритет Sticky Read-Only, детерминированный AST-анализатор риска ShellCommandRiskAnalyzer, 4 режима AgentLocalPermissionMode, безконтекстный классификатор [DEC] и канал пользовательской эскалации (SDD con-runtime-local-permissions AC-1, AC-4 / Sendable / DIP)
//

import Foundation

// MARK: - AC-4: Контракт единого гейта разрешений терминальных команд

/// Контракт рантайм-перехватчика разрешений для инструмента `run_command` (`SDD AC-4`).
///
/// Выполняется строго локально внутри рантайма без изменения определений `LLMToolDefinition`
/// и без инвалидации серверного префиксного KV-кэша (`AC-1`).
nonisolated public protocol CommandPermissionGating: Sendable {
    func evaluate(
        commandLine: String,
        workingDirectoryURL: URL?,
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision
}

// MARK: - AC-4: Реализация CommandPermissionExecutionGate

/// Единый координатор проверки безопасности shell-команды перед передачей в `SandboxExecuting` (`AC-4`).
nonisolated public struct CommandPermissionExecutionGate: CommandPermissionGating, Sendable {

    // MARK: - Константы диагностических сообщений (Zero Magic)

    private enum GateMessages {
        static let stickyReadOnlyDeniedPrefix = "Command blocked by active Sticky Read-Only Mode (/plan or /grill-me): non-read-only shell operations are prohibited ("
        static let stickyReadOnlyDeniedSuffix = ")."
        static let stickyReadOnlyDefaultDetail = "mutating or networked command"
        static let requestReviewReason = "Request Review mode requires explicit approval before running every terminal command."
        static let safeCommandConfirmationReason = "Command requires explicit user confirmation."
        static let userDeniedReasonPrefix = "User denied execution of terminal command: "
        static let missingEscalationHandlerReason = "Command requires user confirmation, but interactive escalation is unavailable."
        static let classifierBlockedPrefix = "Blocked by [DEC] command safety audit: "
    }

    public typealias PermissionModeProvider = @Sendable () async -> AgentLocalPermissionMode
    public typealias DecisionChainProvider = @Sendable (AgentActorTag) async -> [LLMModelDescriptor]
    public typealias StickyReadOnlyChecker = @Sendable (AgentActorTag) async -> Bool
    public typealias EscalationHandler = @Sendable (MCPUserEscalationRequest) async -> AgentEscalationResolution

    // MARK: - Зависимости

    private let riskAnalyzer: any ShellCommandRiskAnalyzing
    private let safetyClassifier: (any CommandSafetyClassifying)?
    private let permissionModeProvider: PermissionModeProvider?
    private let decisionChainProvider: DecisionChainProvider?
    private let stickyReadOnlyChecker: StickyReadOnlyChecker?
    private let homeDirectoryURL: URL
    private let escalationHandler: EscalationHandler?

    public init(
        riskAnalyzer: any ShellCommandRiskAnalyzing = ShellCommandRiskAnalyzer(),
        safetyClassifier: (any CommandSafetyClassifying)? = nil,
        permissionModeProvider: PermissionModeProvider? = nil,
        decisionChainProvider: DecisionChainProvider? = nil,
        stickyReadOnlyChecker: StickyReadOnlyChecker? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        escalationHandler: EscalationHandler? = nil
    ) {
        self.riskAnalyzer = riskAnalyzer
        self.safetyClassifier = safetyClassifier
        self.permissionModeProvider = permissionModeProvider
        self.decisionChainProvider = decisionChainProvider
        self.stickyReadOnlyChecker = stickyReadOnlyChecker
        self.homeDirectoryURL = homeDirectoryURL
        self.escalationHandler = escalationHandler
    }

    // MARK: - Детерминированный порядок проверки (AC-4)

    public func evaluate(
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

        // Шаг 1 (Приоритет Sticky Read-Only): не-read-only команды блокируются мгновенно без эскалации пользователю.
        let isStickyReadOnly: Bool
        if context.blocksMutatingTools {
            isStickyReadOnly = true
        } else {
            isStickyReadOnly = await stickyReadOnlyChecker?(context.actorTag) ?? false
        }
        if isStickyReadOnly, assessment != .safeReadOrTest {
            let detail = Self.reasonsList(from: assessment).joined(separator: "; ")
            let effectiveDetail = detail.isEmpty ? GateMessages.stickyReadOnlyDefaultDetail : detail
            return .deny(
                reason: "\(GateMessages.stickyReadOnlyDeniedPrefix)\(effectiveDetail)\(GateMessages.stickyReadOnlyDeniedSuffix)"
            )
        }

        // Шаг 2: Маршрутизация по выбранному локальному режиму разрешений (Request Review / Default / Auto-Approve / Turbo).
        let effectiveMode = await permissionModeProvider?() ?? context.localPermissionMode
        switch effectiveMode {
        case .requestReview:
            var reasons = Self.reasonsList(from: assessment)
            if reasons.isEmpty {
                reasons = [GateMessages.requestReviewReason]
            }
            return await requestUserConfirmation(commandLine: commandLine, reasons: reasons)

        case .defaultMode:
            switch assessment {
            case .safeReadOrTest:
                return .allow
            case let .ambiguousMutationOrNetwork(reasons),
                 let .criticalDestructive(reasons):
                return await requestUserConfirmation(commandLine: commandLine, reasons: reasons)
            }

        case .autoApprove:
            switch assessment {
            case .safeReadOrTest:
                return .allow
            case let .criticalDestructive(reasons):
                // Критические деструктивные операции и защищённые пути ВСЕГДА требуют явного подтверждения.
                return await requestUserConfirmation(commandLine: commandLine, reasons: reasons)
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
                // Даже в режиме Turbo критические деструктивные команды удерживаются на ручном гейте!
                return await requestUserConfirmation(commandLine: commandLine, reasons: reasons)
            }
        }
    }

    // MARK: - Вспомогательные процедуры классификации и эскалации

    private func evaluateAmbiguousInAutoMode(
        commandLine: String,
        staticReasons: [String],
        context: AgentToolExecutionContext
    ) async -> CommandPermissionGateDecision {
        guard let safetyClassifier else {
            return await requestUserConfirmation(commandLine: commandLine, reasons: staticReasons)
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
            return await requestUserConfirmation(commandLine: commandLine, reasons: combinedReasons)
        case let .block(classifierReason):
            return .deny(reason: "\(GateMessages.classifierBlockedPrefix)\(classifierReason)")
        }
    }

    private func requestUserConfirmation(
        commandLine: String,
        reasons: [String]
    ) async -> CommandPermissionGateDecision {
        guard let escalationHandler else {
            return .deny(reason: GateMessages.missingEscalationHandlerReason)
        }

        let normalizedReasons = reasons.isEmpty ? [GateMessages.safeCommandConfirmationReason] : reasons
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
        return .deny(reason: "\(GateMessages.userDeniedReasonPrefix)\(commandLine)")
    }

    private static func reasonsList(from assessment: ShellCommandRiskAssessment) -> [String] {
        switch assessment {
        case .safeReadOrTest:
            return []
        case let .ambiguousMutationOrNetwork(reasons),
             let .criticalDestructive(reasons):
            return reasons
        }
    }
}

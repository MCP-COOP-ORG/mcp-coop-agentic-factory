// ABOUTME: EngineRuntime/Execution/Tools/RunCommandToolExecutor.swift
// ROLE: Исполнитель инструмента run_command и гейт ParallelAuthorBuildGate для предотвращения конкуренции сборок при параллельной записи.
// BOUNDARIES: Nonisolated-структуры; запрещены UI-диалоги; проверка прав делегируется в CommandPermissionGating и ParallelAuthorBuildGate.
// CONTEXT: Регистрируется в AgentToolDispatcher, защищая .build/DerivedData от блокировок при >= 2 активных пишущих агентах в сессии.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

/// Предохранитель от конкурирующих тяжёлых сборок (`swift build`, `swift test`, `xcodebuild`) при `>= 2` параллельных
/// пишущих агентах в одной сессии.
package struct ParallelAuthorBuildGate: Sendable {
    package static let minimumBlockedConcurrentAuthors = SquadOrchestrationTokens.parallelBuildGateAuthorThreshold

    package enum Decision: Sendable, Equatable {
        case allow
        case block(reason: String)
    }

    private enum Tokens {
        static let commandSegmentDelimiters = CharacterSet(charactersIn: ";\n|&()")
        static let quoteTrimCharacters = CharacterSet(charactersIn: "\"'`$")
        static let flagPrefix = "-"
        static let envEqualsSign: Character = "="
        static let xcodebuildBinary = "xcodebuild"
        static let swiftBinary = "swift"
        static let swiftBuildSubcommands: Set<String> = ["build", "test"]
        static let transparentWrappers: Set<String> = [
            "env", "xcrun", "time", "nice", "nohup", "command"
        ]
        static let blockedPrefix = "[PARALLEL_AUTHOR_BUILD_GATE]: Heavy compilation/test command '"
        static let blockedActiveAuthorsInfix = "' is blocked while "
        static let blockedGuidanceSuffix =
            " write-capable agents are concurrently active in this session to prevent .build/DerivedData lock contention. Finish your scoped file edits and publish complete_handoff so the Verifier or parent Coordinator can run compilation and tests once parallel edits conclude."
    }

    private let activeWriteAgentCountProvider: @Sendable (UUID) async -> Int
    private let activeWriteWorkspaceRootsProvider: (@Sendable (UUID) async -> [String])?

    package init(
        activeWriteAgentCountProvider: @escaping @Sendable (UUID) async -> Int,
        activeWriteWorkspaceRootsProvider: (@Sendable (UUID) async -> [String])? = nil
    ) {
        self.activeWriteAgentCountProvider = activeWriteAgentCountProvider
        self.activeWriteWorkspaceRootsProvider = activeWriteWorkspaceRootsProvider
    }

    /// Проверяет допустимость запуска терминальной команды с учётом числа параллельных пишущих агентов и дизъюнктности
    /// корней.
    package func evaluate(
        commandLine: String,
        sessionID: UUID,
        workspaceRootPath: String? = nil
    ) async -> Decision {
        guard Self.isHeavyBuildOrTestCommand(commandLine) else {
            return .allow
        }
        if let workspaceRootPath, let rootsProvider = activeWriteWorkspaceRootsProvider {
            let activeRoots = await rootsProvider(sessionID)
            if !activeRoots.isEmpty {
                let overlappingCount = Self.countOverlappingRoots(
                    targetRootPath: workspaceRootPath,
                    activeRootPaths: activeRoots
                )
                if overlappingCount < Self.minimumBlockedConcurrentAuthors {
                    return .allow
                }
                return makeBlockedDecision(commandLine: commandLine, activeCount: overlappingCount)
            }
        }
        let activeWriteAuthors = await activeWriteAgentCountProvider(sessionID)
        guard activeWriteAuthors >= Self.minimumBlockedConcurrentAuthors else {
            return .allow
        }
        return makeBlockedDecision(commandLine: commandLine, activeCount: activeWriteAuthors)
    }

    private func makeBlockedDecision(commandLine: String, activeCount: Int) -> Decision {
        let trimmedCommand = commandLine
            .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let reason = "\(Tokens.blockedPrefix)\(trimmedCommand)\(Tokens.blockedActiveAuthorsInfix)"
            + "\(activeCount)\(Tokens.blockedGuidanceSuffix)"
        return .block(reason: reason)
    }

    private static func countOverlappingRoots(
        targetRootPath: String,
        activeRootPaths: [String]
    ) -> Int {
        let canonicalTarget = URL(fileURLWithPath: targetRootPath)
            .resolvingSymlinksInPath()
            .standardizedFileURL.path
        return activeRootPaths.reduce(into: 0) { count, rawRoot in
            let canonicalRoot = URL(fileURLWithPath: rawRoot)
                .resolvingSymlinksInPath()
                .standardizedFileURL.path
            if SandboxTokens.isSubpath(canonicalTarget, withinRoot: canonicalRoot)
                || SandboxTokens.isSubpath(canonicalRoot, withinRoot: canonicalTarget) {
                count += 1
            }
        }
    }

    /// Определяет, запускает ли командная строка `swift build`, `swift test` или `xcodebuild`.
    package static func isHeavyBuildOrTestCommand(_ commandLine: String) -> Bool {
        let segments = commandLine.components(separatedBy: Tokens.commandSegmentDelimiters)
        for segment in segments {
            let rawTokens = segment
                .split(whereSeparator: \.isWhitespace)
                .map { $0.trimmingCharacters(in: Tokens.quoteTrimCharacters) }
                .filter { !$0.isEmpty }
            if segmentInvokesHeavyBuild(tokens: rawTokens) {
                return true
            }
        }
        return false
    }

    private static func segmentInvokesHeavyBuild(tokens: [String]) -> Bool {
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            if isEnvironmentAssignment(token) {
                index += 1
                continue
            }
            let basename = (token as NSString).lastPathComponent.lowercased()
            if Tokens.transparentWrappers.contains(basename) {
                index += 1
                while index < tokens.count, tokens[index].hasPrefix(Tokens.flagPrefix) {
                    index += 1
                }
                continue
            }
            if basename == Tokens.xcodebuildBinary {
                return true
            }
            if basename == Tokens.swiftBinary {
                let remaining = tokens.dropFirst(index + 1)
                if let subcommand = remaining.first(where: { !$0.hasPrefix(Tokens.flagPrefix) })?.lowercased(),
                   Tokens.swiftBuildSubcommands.contains(subcommand) {
                    return true
                }
            }
            return false
        }
        return false
    }

    private static func isEnvironmentAssignment(_ token: String) -> Bool {
        guard !token.hasPrefix(Tokens.flagPrefix),
              let eqIndex = token.firstIndex(of: Tokens.envEqualsSign),
              eqIndex > token.startIndex else {
            return false
        }
        return token[..<eqIndex].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }
}

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command`).
package struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    enum Tokens {
        static let exitCodeLinePrefix = "exit_code: "
        static let durationLinePrefix = "duration_ms: "
        static let timedOutLinePrefix = "timed_out: "
        static let truncatedLinePrefix = "output_truncated: "
        static let shadowStagedPrefix = "shadow_dry_run: staged (+"
        static let shadowModifiedInfix = " ~"
        static let shadowDeletedInfix = " -"
        static let shadowStagedSuffix = ") awaiting user review"
        static let stdoutHeader = "stdout:\n"
        static let stderrHeader = "stderr:\n"
        static let sandboxErrorPrefix = "Sandbox execution failed: "
        static let successExitCode: Int32 = 0
    }

    package typealias EgressProxyEndpointProvider = @Sendable (UUID?) async -> SandboxEgressProxyEndpoint?
    package typealias RoutingContextProvider = @Sendable () async -> (
        policy: SandboxRoutingPolicy,
        isMicroVMReady: Bool
    )
    package typealias ShadowDeltaHandler = @Sendable (ShadowExecutionDelta) async -> Void
    package typealias QuotaProvider = @Sendable () async -> SandboxResourceQuota
    package typealias ZeroSecretEnvironmentProvider = @Sendable () async -> [String: String]

    package let kind: AgentToolKind = .runCommand
    let dependencies: RunCommandToolDependencies

    package init(dependencies: RunCommandToolDependencies = RunCommandToolDependencies()) {
        self.dependencies = dependencies
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            let command = try AgentToolArgumentDecoder.requireString(AgentToolTokens.commandParam, in: args)
            let rawWorkdir = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.workingDirectoryParam,
                in: args
            ) ?? AgentToolTokens.currentDirectoryDot

            let resolvedWorkdir = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawWorkdir,
                intent: .read,
                context: context,
                boundaryValidator: dependencies.boundaryValidator
            )

            let rawTimeout = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.timeoutMsParam, in: args)
                ?? AgentToolTokens.defaultCommandTimeoutMs
            let clampedTimeout = min(
                AgentToolTokens.maxCommandTimeoutMs,
                max(AgentToolTokens.minCommandTimeoutMs, rawTimeout)
            )

            return await executeValidatedCommand(
                callID: callID,
                command: command,
                workingDirectoryURL: resolvedWorkdir.canonicalURL,
                clampedTimeout: clampedTimeout,
                context: context
            )
        }
    }

    private func executeValidatedCommand(
        callID: String,
        command: String,
        workingDirectoryURL: URL,
        clampedTimeout: Int,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        if let blocked = await evaluateCommandGates(
            callID: callID,
            command: command,
            workingDirectoryURL: workingDirectoryURL,
            context: context
        ) {
            return blocked
        }

        let selectedTier = await resolveSandboxTier(
            for: command,
            sessionID: context.sessionID,
            localPermissionMode: context.localPermissionMode
        )
        let quota = await dependencies.quotaProvider?() ?? .defaultValue
        let zeroSecretContext = await resolveZeroSecretLaunchContext(sessionID: context.sessionID)
        let shellExecutablePath = selectedTier == .microVMContainer
            ? AgentToolTokens.microVMShellExecutablePath
            : AgentToolTokens.defaultShellExecutablePath
        let spec = SandboxCommandSpec(
            executablePath: shellExecutablePath,
            arguments: [AgentToolTokens.shellCommandFlag, command],
            workingDirectoryURL: workingDirectoryURL,
            additionalEnvironment: zeroSecretContext.environment,
            timeoutMilliseconds: clampedTimeout,
            tier: selectedTier
        )
        let proxyEndpoint = await dependencies.egressProxyEndpointProvider?(context.workspaceAuthority.sessionID)

        do {
            let (rawResult, stagedNotice) = try await runCommandWithOptionalShadow(
                ShadowExecutionRequest(
                    spec: spec,
                    commandLine: command,
                    workdirURL: workingDirectoryURL,
                    authority: context.workspaceAuthority,
                    proxyEndpoint: proxyEndpoint,
                    quota: quota,
                    zeroSecretContext: zeroSecretContext
                )
            )
            return await buildFinalToolResult(
                callID: callID,
                rawResult: rawResult,
                stagedNotice: stagedNotice,
                selectedTier: selectedTier,
                context: context
            )
        } catch {
            return errorResult(callID: callID, content: "\(Tokens.sandboxErrorPrefix)\(error)")
        }
    }

    private func evaluateCommandGates(
        callID: String,
        command: String,
        workingDirectoryURL: URL,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult? {
        if let parallelAuthorBuildGate = dependencies.parallelAuthorBuildGate {
            let buildDecision = await parallelAuthorBuildGate.evaluate(
                commandLine: command,
                sessionID: context.sessionID,
                workspaceRootPath: context.workspaceAuthority.rootDirectoryURL.path
            )
            if case let .block(reason) = buildDecision {
                return errorResult(callID: callID, content: reason)
            }
        }
        if let permissionGate = dependencies.permissionGate {
            let gateDecision = await permissionGate.evaluate(
                commandLine: command,
                workingDirectoryURL: workingDirectoryURL,
                context: context
            )
            if case let .deny(reason) = gateDecision {
                return errorResult(callID: callID, content: reason)
            }
        }
        return nil
    }

    private func buildFinalToolResult(
        callID: String,
        rawResult: SandboxExecutionResult,
        stagedNotice: String?,
        selectedTier: SandboxTier,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        let executionResult = await scrubExecutionResult(
            rawResult,
            sessionID: context.sessionID,
            tier: selectedTier
        )
        dependencies.readCacheStore?.invalidateBranchOnCommandOrCompaction(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            moduleKind: context.activeModuleKind ?? .thinking
        )
        let formatted = Self.formatCommandOutput(executionResult: executionResult, stagedNotice: stagedNotice)
        if executionResult.exitCode != Tokens.successExitCode || executionResult.wasTimedOut {
            return errorResult(callID: callID, content: formatted)
        }
        return successResult(callID: callID, content: formatted)
    }

    private func resolveSandboxTier(
        for command: String,
        sessionID: UUID,
        localPermissionMode: AgentLocalPermissionMode
    ) async -> SandboxTier {
        let effectiveRouter: any SandboxTierRouting = dependencies.tierRouter ?? SandboxTierRouter()
        let routingContext = await dependencies.routingContextProvider?() ?? (.defaultValue, false)
        let effectivePolicy: SandboxRoutingPolicy = if localPermissionMode == .turbo,
                                                       routingContext.isMicroVMReady,
                                                       routingContext.policy != .seatbeltOnly {
            .preferMicroVM
        } else {
            routingContext.policy
        }
        let selected = effectiveRouter.selectTier(
            for: command,
            policy: effectivePolicy,
            isMicroVMReady: routingContext.isMicroVMReady
        )
        if effectivePolicy == .autoHybrid,
           !routingContext.isMicroVMReady,
           selected == .seatbeltProcess,
           effectiveRouter.selectTier(for: command, policy: .autoHybrid, isMicroVMReady: true) == .microVMContainer {
            await dependencies.auditLogger?.record(
                SecurityAuditEvent(
                    sessionID: sessionID,
                    kind: .tierFallback,
                    summary: "Auto-Hybrid fell back to Tier 1 Seatbelt because OCI Micro-VM is not ready.",
                    target: command,
                    tier: .seatbeltProcess
                )
            )
        }
        return selected
    }

    private static func formatCommandOutput(
        executionResult: SandboxExecutionResult,
        stagedNotice: String?
    ) -> String {
        var lines: [String] = [
            "\(Tokens.exitCodeLinePrefix)\(executionResult.exitCode)",
            "\(Tokens.durationLinePrefix)\(executionResult.durationMilliseconds)",
            "\(Tokens.timedOutLinePrefix)\(executionResult.wasTimedOut)"
        ]
        if executionResult.wasOutputTruncated {
            lines.append("\(Tokens.truncatedLinePrefix)true")
        }
        if let stagedNotice {
            lines.append(stagedNotice)
        }
        if !executionResult.stdoutUTF8.isEmpty {
            lines.append("\(Tokens.stdoutHeader)\(executionResult.stdoutUTF8)")
        }
        if !executionResult.stderrUTF8.isEmpty {
            lines.append("\(Tokens.stderrHeader)\(executionResult.stderrUTF8)")
        }
        return AgentToolArgumentDecoder.truncateOutputIfNeeded(
            lines.joined(separator: AgentToolTokens.newlineString)
        )
    }
}

// ABOUTME: EngineRuntime/Execution/Tools/RunCommandToolExecutor.swift
// ROLE: Исполнитель инструмента run_command в гибридной песочнице Seatbelt/Micro-VM с теневым прогоном APFS CoW.
// BOUNDARIES: Без UI-диалогов; проверка прав делегируется в CommandPermissionGating, запуск — в SandboxExecuting.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command`).
package struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let exitCodeLinePrefix = "exit_code: "
        static let durationLinePrefix = "duration_ms: "
        static let timedOutLinePrefix = "timed_out: "
        static let shadowStagedPrefix = "shadow_dry_run: staged (+"
        static let shadowModifiedInfix = " ~"
        static let shadowDeletedInfix = " -"
        static let shadowStagedSuffix = ") awaiting user review"
        static let stdoutHeader = "stdout:\n"
        static let stderrHeader = "stderr:\n"
        static let sandboxErrorPrefix = "Sandbox execution failed: "
        static let successExitCode: Int32 = 0
    }

    package typealias EgressProxyEndpointProvider = @Sendable () async -> SandboxEgressProxyEndpoint?
    package typealias RoutingContextProvider = @Sendable () async -> (
        policy: SandboxRoutingPolicy,
        isMicroVMReady: Bool
    )
    package typealias ShadowDeltaHandler = @Sendable (ShadowExecutionDelta) async -> Void

    package let kind: AgentToolKind = .runCommand
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let permissionGate: any CommandPermissionGating?
    private let egressProxyEndpointProvider: EgressProxyEndpointProvider?
    private let tierRouter: any SandboxTierRouting?
    private let routingContextProvider: RoutingContextProvider?
    private let shadowDryRunService: any ShadowWorkspaceDryRunning?
    private let onShadowDeltaStaged: ShadowDeltaHandler?
    private let onShadowDeltaAutoCommitted: ShadowDeltaHandler?
    private let readCacheStore: ToolOutputReadCacheStore?

    package init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        permissionGate: any CommandPermissionGating? = nil,
        egressProxyEndpointProvider: EgressProxyEndpointProvider? = nil,
        tierRouter: any SandboxTierRouting? = nil,
        routingContextProvider: RoutingContextProvider? = nil,
        shadowDryRunService: any ShadowWorkspaceDryRunning? = nil,
        onShadowDeltaStaged: ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: ShadowDeltaHandler? = nil,
        readCacheStore: ToolOutputReadCacheStore? = nil
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.boundaryValidator = boundaryValidator
        self.permissionGate = permissionGate
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.tierRouter = tierRouter
        self.routingContextProvider = routingContextProvider
        self.shadowDryRunService = shadowDryRunService
        self.onShadowDeltaStaged = onShadowDeltaStaged
        self.onShadowDeltaAutoCommitted = onShadowDeltaAutoCommitted
        self.readCacheStore = readCacheStore
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID,
                                   argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let command = try AgentToolArgumentDecoder.requireString(AgentToolTokens.commandParam, in: args)
            let rawWorkdir = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.workingDirectoryParam,
                in: args
            ) ?? AgentToolTokens.currentDirectoryDot

            let resolvedWorkdir = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawWorkdir,
                intent: .read,
                context: context,
                boundaryValidator: boundaryValidator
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
        if let permissionGate {
            let gateDecision = await permissionGate.evaluate(
                commandLine: command,
                workingDirectoryURL: workingDirectoryURL,
                context: context
            )
            if case let .deny(reason) = gateDecision {
                return errorResult(callID: callID, content: reason)
            }
        }

        let selectedTier = await resolveSandboxTier(for: command)
        let spec = SandboxCommandSpec(
            executablePath: AgentToolTokens.defaultShellExecutablePath,
            arguments: [AgentToolTokens.shellCommandFlag, command],
            workingDirectoryURL: workingDirectoryURL,
            timeoutMilliseconds: clampedTimeout,
            tier: selectedTier
        )
        let proxyEndpoint = await egressProxyEndpointProvider?()

        do {
            let (executionResult, stagedNotice) = try await runCommandWithOptionalShadow(
                spec: spec,
                commandLine: command,
                workdirURL: workingDirectoryURL,
                authority: context.workspaceAuthority,
                proxyEndpoint: proxyEndpoint
            )

            readCacheStore?.invalidateBranchOnCommandOrCompaction(
                sessionID: context.sessionID,
                actorTag: context.actorTag,
                moduleKind: context.activeModuleKind ?? .thinking
            )

            let formatted = Self.formatCommandOutput(executionResult: executionResult, stagedNotice: stagedNotice)
            if executionResult.exitCode != Tokens.successExitCode || executionResult.wasTimedOut {
                return errorResult(callID: callID, content: formatted)
            }
            return successResult(callID: callID, content: formatted)
        } catch {
            return errorResult(callID: callID, content: "\(Tokens.sandboxErrorPrefix)\(error)")
        }
    }

    private func resolveSandboxTier(for command: String) async -> SandboxTier {
        guard let tierRouter else { return .seatbeltProcess }
        let routingContext = await routingContextProvider?() ?? (.defaultValue, false)
        return tierRouter.selectTier(
            for: command,
            policy: routingContext.policy,
            isMicroVMReady: routingContext.isMicroVMReady
        )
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

    private func runCommandWithOptionalShadow(
        spec: SandboxCommandSpec,
        commandLine: String,
        workdirURL: URL,
        authority: WorkspaceAuthority,
        proxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws -> (SandboxExecutionResult, String?) {
        guard let shadowDryRunService else {
            let direct = try await sandboxExecutor.execute(
                command: spec,
                authority: authority,
                egressProxyEndpoint: proxyEndpoint
            )
            return (direct, nil)
        }

        let effectiveRouter: any SandboxTierRouting = tierRouter ?? SandboxTierRouter()
        let shadowPlan = effectiveRouter.evaluateShadowPlan(
            for: commandLine,
            workspaceRootURL: authority.rootDirectoryURL,
            workingDirectoryURL: workdirURL
        )
        guard shadowPlan.shouldRunInShadow else {
            let direct = try await sandboxExecutor.execute(
                command: spec,
                authority: authority,
                egressProxyEndpoint: proxyEndpoint
            )
            return (direct, nil)
        }

        let dryRun = try await shadowDryRunService.executeDryRun(
            command: spec,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: sandboxExecutor,
            egressProxyEndpoint: proxyEndpoint,
            forceManualReview: shadowPlan.forceManualReview
        )
        let executionResult = dryRun.executionResult
        let succeeded = (executionResult.exitCode == Tokens.successExitCode && !executionResult.wasTimedOut)

        guard !dryRun.delta.isEmpty else {
            return (executionResult, nil)
        }
        guard succeeded else {
            await shadowDryRunService.discardShadowWorkspace(dryRun.delta)
            return (executionResult, nil)
        }

        if dryRun.delta.requiresManualReview {
            await onShadowDeltaStaged?(dryRun.delta)
            let notice = "\(Tokens.shadowStagedPrefix)\(dryRun.delta.createdCount)"
                + "\(Tokens.shadowModifiedInfix)\(dryRun.delta.modifiedCount)"
                + "\(Tokens.shadowDeletedInfix)\(dryRun.delta.deletedCount)\(Tokens.shadowStagedSuffix)"
            return (executionResult, notice)
        }

        try await shadowDryRunService.commitDeltaToWorkspace(
            dryRun.delta,
            liveWorkspaceRootURL: authority.rootDirectoryURL
        )
        await onShadowDeltaAutoCommitted?(dryRun.delta)
        return (executionResult, nil)
    }
}

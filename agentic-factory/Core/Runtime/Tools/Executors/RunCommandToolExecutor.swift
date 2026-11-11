//
//  RunCommandToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента run_command(command, working_directory?, timeout_ms?) внутри гибридной песочницы Seatbelt / Micro-VM с поддержкой теневого прогона APFS CoW (SDD AC-5, AC-6 / SRP / OCP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command` — `AC-5`, `AC-6`).
nonisolated public struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    private enum Labels {
        static let exitCodeLinePrefix = "exit_code: "
        static let durationLinePrefix = "duration_ms: "
        static let timedOutLinePrefix = "timed_out: "
        static let shadowStagedPrefix = "shadow_dry_run: staged ("
        static let shadowStagedSuffix = ") awaiting user review"
        static let stdoutHeader = "stdout:\n"
        static let stderrHeader = "stderr:\n"
        static let sandboxErrorPrefix = "Sandbox execution failed: "
    }

    public typealias EgressProxyEndpointProvider = @Sendable () async -> SandboxEgressProxyEndpoint?
    public typealias RoutingContextProvider = @Sendable () async -> (policy: SandboxRoutingPolicy, isMicroVMReady: Bool)
    public typealias ShadowDeltaHandler = @Sendable (ShadowExecutionDelta) async -> Void

    public let kind: AgentToolKind = .runCommand
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let permissionGate: (any CommandPermissionGating)?
    private let egressProxyEndpointProvider: EgressProxyEndpointProvider?
    private let tierRouter: (any SandboxTierRouting)?
    private let routingContextProvider: RoutingContextProvider?
    private let shadowDryRunService: (any ShadowWorkspaceDryRunning)?
    private let onShadowDeltaStaged: ShadowDeltaHandler?
    private let onShadowDeltaAutoCommitted: ShadowDeltaHandler?

    public init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        permissionGate: (any CommandPermissionGating)? = nil,
        egressProxyEndpointProvider: EgressProxyEndpointProvider? = nil,
        tierRouter: (any SandboxTierRouting)? = nil,
        routingContextProvider: RoutingContextProvider? = nil,
        shadowDryRunService: (any ShadowWorkspaceDryRunning)? = nil,
        onShadowDeltaStaged: ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: ShadowDeltaHandler? = nil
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
    }

    public func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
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

            if let permissionGate {
                let gateDecision = await permissionGate.evaluate(
                    commandLine: command,
                    workingDirectoryURL: resolvedWorkdir.canonicalURL,
                    context: context
                )
                if case let .deny(reason) = gateDecision {
                    return errorResult(callID: callID, content: reason)
                }
            }

            let selectedTier: SandboxTier
            if let tierRouter {
                let routingContext = await routingContextProvider?() ?? (.defaultValue, false)
                selectedTier = tierRouter.selectTier(
                    for: command,
                    policy: routingContext.policy,
                    isMicroVMReady: routingContext.isMicroVMReady
                )
            } else {
                selectedTier = .seatbeltProcess
            }

            let spec = SandboxCommandSpec(
                executablePath: AgentToolTokens.defaultShellExecutablePath,
                arguments: [AgentToolTokens.shellCommandFlag, command],
                workingDirectoryURL: resolvedWorkdir.canonicalURL,
                timeoutMilliseconds: clampedTimeout,
                tier: selectedTier
            )

            let proxyEndpoint = await egressProxyEndpointProvider?()

            do {
                let (executionResult, stagedNotice) = try await runCommandWithOptionalShadow(
                    spec: spec,
                    commandLine: command,
                    workdirURL: resolvedWorkdir.canonicalURL,
                    authority: context.workspaceAuthority,
                    proxyEndpoint: proxyEndpoint
                )

                var lines: [String] = [
                    "\(Labels.exitCodeLinePrefix)\(executionResult.exitCode)",
                    "\(Labels.durationLinePrefix)\(executionResult.durationMilliseconds)",
                    "\(Labels.timedOutLinePrefix)\(executionResult.wasTimedOut)"
                ]
                if let stagedNotice {
                    lines.append(stagedNotice)
                }

                let stdout = executionResult.stdoutUTF8
                if !stdout.isEmpty {
                    lines.append("\(Labels.stdoutHeader)\(stdout)")
                }

                let stderr = executionResult.stderrUTF8
                if !stderr.isEmpty {
                    lines.append("\(Labels.stderrHeader)\(stderr)")
                }

                let formatted = AgentToolArgumentDecoder.truncateOutputIfNeeded(
                    lines.joined(separator: AgentToolTokens.newlineString)
                )
                if executionResult.exitCode != 0 || executionResult.wasTimedOut {
                    return errorResult(callID: callID, content: formatted)
                }
                return successResult(callID: callID, content: formatted)
            } catch {
                return errorResult(callID: callID, content: "\(Labels.sandboxErrorPrefix)\(error)")
            }
        }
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
        let succeeded = (executionResult.exitCode == 0 && !executionResult.wasTimedOut)

        guard !dryRun.delta.isEmpty else {
            return (executionResult, nil)
        }
        guard succeeded else {
            await shadowDryRunService.discardShadowWorkspace(dryRun.delta)
            return (executionResult, nil)
        }

        if dryRun.delta.requiresManualReview {
            await onShadowDeltaStaged?(dryRun.delta)
            let notice = "\(Labels.shadowStagedPrefix)+\(dryRun.delta.createdCount) ~\(dryRun.delta.modifiedCount) -\(dryRun.delta.deletedCount)\(Labels.shadowStagedSuffix)"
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

// ABOUTME: EngineRuntime/Execution/Tools/RunCommandToolExecutor.swift
// ROLE: Исполнитель инструмента run_command в гибридной песочнице Seatbelt/Micro-VM с теневым прогоном APFS CoW.
// BOUNDARIES: Nonisolated-структура; запрещены UI-диалоги; проверка прав делегируется в CommandPermissionGating, запуск — в SandboxExecuting.
// CONTEXT: Регистрируется в AgentToolDispatcher, используя RunCommandToolDependencies и Zero-Secret контекст запуска EngineSandbox.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command`).
package struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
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
    package typealias ContourBadgeHandler = @Sendable (ActiveSandboxContourBadge) async -> Void

    package let kind: AgentToolKind = .runCommand
    private let dependencies: RunCommandToolDependencies

    private var sandboxExecutor: any SandboxExecuting {
        dependencies.sandboxExecutor
    }

    private var seatbeltRuntime: any SandboxRuntimePort? {
        dependencies.seatbeltRuntime
    }

    private var microVMRuntime: any SandboxRuntimePort? {
        dependencies.microVMRuntime
    }

    private var boundaryValidator: PathCanonicalizer {
        dependencies.boundaryValidator
    }

    private var permissionGate: any CommandPermissionGating? {
        dependencies.permissionGate
    }

    private var egressProxyEndpointProvider: EgressProxyEndpointProvider? {
        dependencies.egressProxyEndpointProvider
    }

    private var tierRouter: any SandboxTierRouting? {
        dependencies.tierRouter
    }

    private var routingContextProvider: RoutingContextProvider? {
        dependencies.routingContextProvider
    }

    private var shadowDryRunService: any ShadowWorkspaceDryRunning? {
        dependencies.shadowDryRunService
    }

    private var onShadowDeltaStaged: ShadowDeltaHandler? {
        dependencies.onShadowDeltaStaged
    }

    private var onShadowDeltaAutoCommitted: ShadowDeltaHandler? {
        dependencies.onShadowDeltaAutoCommitted
    }

    private var readCacheStore: ToolOutputReadCacheStore? {
        dependencies.readCacheStore
    }

    var zeroSecretGateway: ZeroSecretGatewayService? {
        dependencies.zeroSecretGateway
    }

    var zeroSecretEnvironmentProvider: ZeroSecretEnvironmentProvider? {
        dependencies.zeroSecretEnvironmentProvider
    }

    private var dlpScrubber: any OutputDLPScrubbing? {
        dependencies.dlpScrubber
    }

    private var quotaProvider: QuotaProvider? {
        dependencies.quotaProvider
    }

    private var onContourBadgeUpdated: ContourBadgeHandler? {
        dependencies.onContourBadgeUpdated
    }

    private var auditLogger: any SecurityAuditLogging? {
        dependencies.auditLogger
    }

    package init(dependencies: RunCommandToolDependencies = RunCommandToolDependencies()) {
        self.dependencies = dependencies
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

        let selectedTier = await resolveSandboxTier(
            for: command,
            sessionID: context.sessionID,
            localPermissionMode: context.localPermissionMode
        )
        let quota = await quotaProvider?() ?? .defaultValue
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
        let proxyEndpoint = await egressProxyEndpointProvider?(context.workspaceAuthority.sessionID)

        do {
            let (rawResult, stagedNotice) = try await runCommandWithOptionalShadow(
                spec: spec,
                commandLine: command,
                workdirURL: workingDirectoryURL,
                authority: context.workspaceAuthority,
                proxyEndpoint: proxyEndpoint,
                quota: quota,
                zeroSecretContext: zeroSecretContext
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
        await onContourBadgeUpdated?(
            ActiveSandboxContourBadge(
                tier: selectedTier,
                isShadowDryRunActive: stagedNotice != nil,
                blockedThreatsCount: 0,
                latestEventKind: nil
            )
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
    }

    private func resolveSandboxTier(
        for command: String,
        sessionID: UUID,
        localPermissionMode: AgentLocalPermissionMode
    ) async -> SandboxTier {
        let effectiveRouter: any SandboxTierRouting = tierRouter ?? SandboxTierRouter()
        let routingContext = await routingContextProvider?() ?? (.defaultValue, false)
        // В режиме Turbo автоматически предпочитаем изолированный Tier 2 Micro-VM (если он готов и не запрещён явно).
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
            await auditLogger?.record(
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

    private func scrubExecutionResult(
        _ result: SandboxExecutionResult,
        sessionID: UUID,
        tier: SandboxTier
    ) async -> SandboxExecutionResult {
        guard let dlpScrubber else { return result }
        let sessionSecrets = await zeroSecretGateway?.activeSessionSecrets() ?? []
        let stdoutText = String(decoding: result.stdout, as: UTF8.self)
        let stderrText = String(decoding: result.stderr, as: UTF8.self)
        let scrubbedOut = await dlpScrubber.scrubAndAudit(
            stdoutText,
            sessionSecrets: sessionSecrets,
            sessionID: sessionID,
            source: "run_command.stdout",
            tier: tier
        )
        let scrubbedErr = await dlpScrubber.scrubAndAudit(
            stderrText,
            sessionSecrets: sessionSecrets,
            sessionID: sessionID,
            source: "run_command.stderr",
            tier: tier
        )
        guard scrubbedOut.didRedact || scrubbedErr.didRedact else { return result }
        return SandboxExecutionResult(
            exitCode: result.exitCode,
            stdout: scrubbedOut.didRedact ? Data(scrubbedOut.text.utf8) : result.stdout,
            stderr: scrubbedErr.didRedact ? Data(scrubbedErr.text.utf8) : result.stderr,
            durationMilliseconds: result.durationMilliseconds,
            wasTimedOut: result.wasTimedOut,
            wasOutputTruncated: result.wasOutputTruncated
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

    private func runCommandWithOptionalShadow(
        spec: SandboxCommandSpec,
        commandLine: String,
        workdirURL: URL,
        authority: WorkspaceAuthority,
        proxyEndpoint: SandboxEgressProxyEndpoint?,
        quota: SandboxResourceQuota = .defaultValue,
        zeroSecretContext: ZeroSecretLaunchContext = ZeroSecretLaunchContext(environment: [:], gatewayPort: nil)
    ) async throws -> (SandboxExecutionResult, String?) {
        guard let shadowDryRunService else {
            let direct = try await executeDirectCommand(
                spec: spec,
                authority: authority,
                proxyEndpoint: proxyEndpoint,
                quota: quota,
                zeroSecretContext: zeroSecretContext
            )
            return (direct, nil)
        }

        let effectiveRouter: any SandboxTierRouting = tierRouter ?? SandboxTierRouter()
        let shadowPlan = effectiveRouter.evaluateShadowPlan(
            for: commandLine,
            workspaceRootURL: authority.rootDirectoryURL,
            workingDirectoryURL: workdirURL
        )
        let skipShadowForMicroVMReadOnly = spec.tier == .microVMContainer
            && (effectiveRouter as? SandboxTierRouter)?.isReadOnlyMicroVMGuestInspection(
                commandLine,
                workspaceRootURL: authority.rootDirectoryURL,
                workingDirectoryURL: workdirURL
            ) == true
        guard shadowPlan.shouldRunInShadow, !skipShadowForMicroVMReadOnly else {
            let direct = try await executeDirectCommand(
                spec: spec,
                authority: authority,
                proxyEndpoint: proxyEndpoint,
                quota: quota,
                zeroSecretContext: zeroSecretContext
            )
            return (direct, nil)
        }

        let adapter =
            DirectTierSandboxAdapter { shadowSpec, shadowAuthority, shadowProxy throws(SandboxExecutionError) in
                try await self.executeDirectCommand(
                    spec: shadowSpec,
                    authority: shadowAuthority,
                    proxyEndpoint: shadowProxy,
                    quota: quota,
                    zeroSecretContext: zeroSecretContext
                )
            }
        let dryRun = try await shadowDryRunService.executeDryRun(
            command: spec,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: adapter,
            egressProxyEndpoint: proxyEndpoint,
            forceManualReview: shadowPlan.forceManualReview
        )
        return try await processShadowDryRunOutcome(
            dryRun,
            shadowDryRunService: shadowDryRunService,
            authority: authority
        )
    }

    private func processShadowDryRunOutcome(
        _ dryRun: ShadowDryRunOutcome,
        shadowDryRunService: any ShadowWorkspaceDryRunning,
        authority: WorkspaceAuthority
    ) async throws -> (SandboxExecutionResult, String?) {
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

    private func executeDirectCommand(
        spec: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        proxyEndpoint: SandboxEgressProxyEndpoint?,
        quota: SandboxResourceQuota,
        zeroSecretContext: ZeroSecretLaunchContext
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let runtime: any SandboxRuntimePort? = switch spec.tier {
        case .seatbeltProcess:
            seatbeltRuntime
        case .microVMContainer:
            microVMRuntime
        }
        guard let runtime else {
            return try await sandboxExecutor.execute(
                command: spec,
                authority: authority,
                egressProxyEndpoint: proxyEndpoint
            )
        }
        let sessionRequest = SandboxSessionCreateRequest(
            workspaceAuthority: authority,
            resourceQuota: quota,
            egressProxyEndpoint: proxyEndpoint,
            zeroSecretEnvironment: zeroSecretContext.environment,
            zeroSecretGatewayPort: zeroSecretContext.gatewayPort
        )
        let handle = try await runtime.createSession(sessionRequest)
        do {
            let result = try await runtime.execute(
                SandboxExecRequest(sessionID: handle.sessionID, commandSpec: spec, resourceQuota: quota)
            )
            await runtime.destroySession(sessionID: handle.sessionID)
            return result
        } catch {
            await runtime.destroySession(sessionID: handle.sessionID)
            throw error
        }
    }
}

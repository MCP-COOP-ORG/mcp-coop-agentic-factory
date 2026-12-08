// ABOUTME: EngineRuntime/Execution/Tools/RunCommandToolExecutor+Dependencies.swift
// ROLE: Конфигурация зависимостей RunCommandToolDependencies, Zero-Secret окружение и контур теневого/прямого запуска песочницы.
// BOUNDARIES: Nonisolated-модуль; запрещены прямые UI-диалоги, @MainActor и обход политик безопасности EngineSandbox.
// CONTEXT: Собирает порты песочницы, ParallelAuthorBuildGate, гейта разрешений и адаптер ShadowWorkspaceDryRunService для RunCommandToolExecutor.

package import Domain
package import EngineSandbox
package import Foundation

/// Контейнер Zero-Trust сервисов, передаваемый из `AppComposition` в оркестратор и диспетчер инструментов.
package struct ZeroTrustRuntimeDependencies: Sendable {
    package var seatbeltRuntime: any SandboxRuntimePort?
    package var microVMRuntime: any SandboxRuntimePort?
    package var dlpScrubber: any OutputDLPScrubbing?
    package var zeroSecretGateway: ZeroSecretGatewayService?
    package var auditLogger: any SecurityAuditLogging?

    package init(
        seatbeltRuntime: any SandboxRuntimePort? = nil,
        microVMRuntime: any SandboxRuntimePort? = nil,
        dlpScrubber: any OutputDLPScrubbing? = nil,
        zeroSecretGateway: ZeroSecretGatewayService? = nil,
        auditLogger: any SecurityAuditLogging? = nil
    ) {
        self.seatbeltRuntime = seatbeltRuntime
        self.microVMRuntime = microVMRuntime
        self.dlpScrubber = dlpScrubber
        self.zeroSecretGateway = zeroSecretGateway
        self.auditLogger = auditLogger
    }
}

/// Инкапсулирует зависимости исполнения и контуры безопасности для `RunCommandToolExecutor`.
package struct RunCommandToolDependencies: Sendable {
    package var sandboxExecutor: any SandboxExecuting
    package var seatbeltRuntime: any SandboxRuntimePort?
    package var microVMRuntime: any SandboxRuntimePort?
    package var boundaryValidator: PathCanonicalizer
    package var permissionGate: any CommandPermissionGating?
    package var parallelAuthorBuildGate: ParallelAuthorBuildGate?
    package var egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
    package var tierRouter: any SandboxTierRouting?
    package var routingContextProvider: RunCommandToolExecutor.RoutingContextProvider?
    package var shadowDryRunService: any ShadowWorkspaceDryRunning?
    package var onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler?
    package var onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler?
    package var readCacheStore: ToolOutputReadCacheStore?
    package var zeroSecretGateway: ZeroSecretGatewayService?
    package var zeroSecretEnvironmentProvider: RunCommandToolExecutor.ZeroSecretEnvironmentProvider?
    package var dlpScrubber: any OutputDLPScrubbing?
    package var quotaProvider: RunCommandToolExecutor.QuotaProvider?
    package var auditLogger: any SecurityAuditLogging?

    package init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        seatbeltRuntime: any SandboxRuntimePort? = nil,
        microVMRuntime: any SandboxRuntimePort? = nil,
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        permissionGate: any CommandPermissionGating? = nil,
        parallelAuthorBuildGate: ParallelAuthorBuildGate? = nil,
        egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider? = nil,
        tierRouter: any SandboxTierRouting? = nil,
        routingContextProvider: RunCommandToolExecutor.RoutingContextProvider? = nil,
        shadowDryRunService: any ShadowWorkspaceDryRunning? = nil,
        onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        readCacheStore: ToolOutputReadCacheStore? = nil,
        zeroSecretGateway: ZeroSecretGatewayService? = nil,
        zeroSecretEnvironmentProvider: RunCommandToolExecutor.ZeroSecretEnvironmentProvider? = nil,
        dlpScrubber: any OutputDLPScrubbing? = OutputDLPScrubber(),
        quotaProvider: RunCommandToolExecutor.QuotaProvider? = nil,
        auditLogger: any SecurityAuditLogging? = nil
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.seatbeltRuntime = seatbeltRuntime
        self.microVMRuntime = microVMRuntime
        self.boundaryValidator = boundaryValidator
        self.permissionGate = permissionGate
        self.parallelAuthorBuildGate = parallelAuthorBuildGate
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.tierRouter = tierRouter
        self.routingContextProvider = routingContextProvider
        self.shadowDryRunService = shadowDryRunService
        self.onShadowDeltaStaged = onShadowDeltaStaged
        self.onShadowDeltaAutoCommitted = onShadowDeltaAutoCommitted
        self.readCacheStore = readCacheStore
        self.zeroSecretGateway = zeroSecretGateway
        self.zeroSecretEnvironmentProvider = zeroSecretEnvironmentProvider
        self.dlpScrubber = dlpScrubber
        self.quotaProvider = quotaProvider
        self.auditLogger = auditLogger
    }
}

// MARK: - Вспомогательные методы Zero-Secret, DLP и Shadow Dry-Run исполнения

extension RunCommandToolExecutor {
    struct ZeroSecretLaunchContext: Sendable {
        let environment: [String: String]
        let gatewayPort: UInt16?
    }

    struct ShadowExecutionRequest: Sendable {
        let spec: SandboxCommandSpec
        let commandLine: String
        let workdirURL: URL
        let authority: WorkspaceAuthority
        let proxyEndpoint: SandboxEgressProxyEndpoint?
        let quota: SandboxResourceQuota
        let zeroSecretContext: ZeroSecretLaunchContext
    }

    func resolveZeroSecretLaunchContext(sessionID: UUID) async -> ZeroSecretLaunchContext {
        if let zeroSecretEnvironmentProvider = dependencies.zeroSecretEnvironmentProvider {
            let customEnv = await zeroSecretEnvironmentProvider()
            let currentPort = await dependencies.zeroSecretGateway?.currentEndpoint(for: sessionID)?.port
            return ZeroSecretLaunchContext(
                environment: customEnv,
                gatewayPort: currentPort ?? Self.extractLoopbackGatewayPort(from: customEnv)
            )
        }
        guard let zeroSecretGateway = dependencies.zeroSecretGateway else {
            return ZeroSecretLaunchContext(environment: [:], gatewayPort: nil)
        }
        let configuredBindings = await zeroSecretGateway.currentBindings().filter(\.isKeychainConfigured)
        guard !configuredBindings.isEmpty else {
            let existingPort = await zeroSecretGateway.currentEndpoint(for: sessionID)?.port
            return ZeroSecretLaunchContext(environment: [:], gatewayPort: existingPort)
        }
        guard let endpoint = try? await zeroSecretGateway.start(sessionID: sessionID) else {
            return ZeroSecretLaunchContext(environment: [:], gatewayPort: nil)
        }
        return ZeroSecretLaunchContext(
            environment: endpoint.sandboxEnvironmentVariables(for: configuredBindings),
            gatewayPort: endpoint.port
        )
    }

    func scrubExecutionResult(
        _ result: SandboxExecutionResult,
        sessionID: UUID,
        tier: SandboxTier
    ) async -> SandboxExecutionResult {
        guard let dlpScrubber = dependencies.dlpScrubber else { return result }
        let sessionSecrets = await dependencies.zeroSecretGateway?.activeSessionSecrets() ?? []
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

    func runCommandWithOptionalShadow(
        _ request: ShadowExecutionRequest
    ) async throws -> (SandboxExecutionResult, String?) {
        guard let shadowDryRunService = dependencies.shadowDryRunService else {
            let direct = try await executeDirectCommand(
                spec: request.spec,
                authority: request.authority,
                proxyEndpoint: request.proxyEndpoint,
                quota: request.quota,
                zeroSecretContext: request.zeroSecretContext
            )
            return (direct, nil)
        }

        let effectiveRouter: any SandboxTierRouting = dependencies.tierRouter ?? SandboxTierRouter()
        let shadowPlan = effectiveRouter.evaluateShadowPlan(
            for: request.commandLine,
            workspaceRootURL: request.authority.rootDirectoryURL,
            workingDirectoryURL: request.workdirURL
        )
        let skipShadowForMicroVMReadOnly = request.spec.tier == .microVMContainer
            && (effectiveRouter as? SandboxTierRouter)?.isReadOnlyMicroVMGuestInspection(
                request.commandLine,
                workspaceRootURL: request.authority.rootDirectoryURL,
                workingDirectoryURL: request.workdirURL
            ) == true
        guard shadowPlan.shouldRunInShadow, !skipShadowForMicroVMReadOnly else {
            let direct = try await executeDirectCommand(
                spec: request.spec,
                authority: request.authority,
                proxyEndpoint: request.proxyEndpoint,
                quota: request.quota,
                zeroSecretContext: request.zeroSecretContext
            )
            return (direct, nil)
        }

        let adapter = makeDirectShadowAdapter(quota: request.quota, zeroSecretContext: request.zeroSecretContext)
        let dryRun = try await shadowDryRunService.executeDryRun(
            command: request.spec,
            commandLine: request.commandLine,
            authority: request.authority,
            sandboxExecutor: adapter,
            egressProxyEndpoint: request.proxyEndpoint,
            forceManualReview: shadowPlan.forceManualReview
        )
        return try await processShadowDryRunOutcome(
            dryRun,
            shadowDryRunService: shadowDryRunService,
            authority: request.authority
        )
    }

    private func makeDirectShadowAdapter(
        quota: SandboxResourceQuota,
        zeroSecretContext: ZeroSecretLaunchContext
    ) -> DirectTierSandboxAdapter {
        DirectTierSandboxAdapter { shadowSpec, shadowAuthority, shadowProxy throws(SandboxExecutionError) in
            try await self.executeDirectCommand(
                spec: shadowSpec,
                authority: shadowAuthority,
                proxyEndpoint: shadowProxy,
                quota: quota,
                zeroSecretContext: zeroSecretContext
            )
        }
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
            await dependencies.onShadowDeltaStaged?(dryRun.delta)
            let notice = "\(Tokens.shadowStagedPrefix)\(dryRun.delta.createdCount)"
                + "\(Tokens.shadowModifiedInfix)\(dryRun.delta.modifiedCount)"
                + "\(Tokens.shadowDeletedInfix)\(dryRun.delta.deletedCount)\(Tokens.shadowStagedSuffix)"
            return (executionResult, notice)
        }
        try await shadowDryRunService.commitDeltaToWorkspace(
            dryRun.delta,
            liveWorkspaceRootURL: authority.rootDirectoryURL
        )
        await dependencies.onShadowDeltaAutoCommitted?(dryRun.delta)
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
            dependencies.seatbeltRuntime
        case .microVMContainer:
            dependencies.microVMRuntime
        }
        guard let runtime else {
            return try await dependencies.sandboxExecutor.execute(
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

    private static func extractLoopbackGatewayPort(from environment: [String: String]) -> UInt16? {
        for value in environment.values {
            guard let url = URL(string: value),
                  url.host == SandboxTokens.zeroSecretGatewayHost,
                  url.path.hasPrefix(SandboxTokens.zeroSecretGatewayVaultPrefix),
                  let rawPort = url.port,
                  let port = UInt16(exactly: rawPort) else {
                continue
            }
            return port
        }
        return nil
    }
}

/// Адаптер прямого выполнения в целевом контуре (`Seatbelt`/`Micro-VM`) для передачи в `ShadowWorkspaceDryRunService`.
struct DirectTierSandboxAdapter: SandboxExecuting {
    let executeHandler: @Sendable (
        SandboxCommandSpec,
        WorkspaceAuthority,
        SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await executeHandler(command, authority, nil)
    }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await executeHandler(command, authority, egressProxyEndpoint)
    }
}

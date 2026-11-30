// ABOUTME: EngineRuntime/Execution/Tools/RunCommandToolExecutor+Dependencies.swift
// ROLE: Конфигурация зависимостей и политик безопасности RunCommandToolDependencies для RunCommandToolExecutor.
// BOUNDARIES: Nonisolated-контейнер Sendable-портов; запрещены прямая логика исполнения команд, файловый I/O и зависимости от SwiftUI.
// CONTEXT: Собирает порты песочницы, Zero-Trust эгресса, гейта разрешений и провайдеров политик для RunCommandToolExecutor.

package import Domain
package import EngineSandbox
import Foundation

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
    package var onContourBadgeUpdated: RunCommandToolExecutor.ContourBadgeHandler?
    package var auditLogger: any SecurityAuditLogging?

    package init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        seatbeltRuntime: any SandboxRuntimePort? = nil,
        microVMRuntime: any SandboxRuntimePort? = nil,
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        permissionGate: any CommandPermissionGating? = nil,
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
        onContourBadgeUpdated: RunCommandToolExecutor.ContourBadgeHandler? = nil,
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.seatbeltRuntime = seatbeltRuntime
        self.microVMRuntime = microVMRuntime
        self.boundaryValidator = boundaryValidator
        self.permissionGate = permissionGate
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
        self.onContourBadgeUpdated = onContourBadgeUpdated
        self.auditLogger = auditLogger
    }
}

/// Адаптер прямого выполнения в целевом контуре (`Seatbelt`/`Micro-VM`) для передачи в `ShadowWorkspaceDryRunService`.
extension RunCommandToolExecutor {
    struct ZeroSecretLaunchContext: Sendable {
        let environment: [String: String]
        let gatewayPort: UInt16?
    }

    func resolveZeroSecretLaunchContext(sessionID: UUID) async -> ZeroSecretLaunchContext {
        if let zeroSecretEnvironmentProvider {
            let customEnv = await zeroSecretEnvironmentProvider()
            let currentPort = await zeroSecretGateway?.currentEndpoint(for: sessionID)?.port
            return ZeroSecretLaunchContext(
                environment: customEnv,
                gatewayPort: currentPort ?? Self.extractLoopbackGatewayPort(from: customEnv)
            )
        }
        guard let zeroSecretGateway else {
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

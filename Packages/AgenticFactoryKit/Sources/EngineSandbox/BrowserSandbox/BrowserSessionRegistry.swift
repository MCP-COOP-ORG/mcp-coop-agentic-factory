// ABOUTME: EngineSandbox/BrowserSandbox/BrowserSessionRegistry.swift
// ROLE: Реестр эфемерных сессий браузера по sessionID с синхронизацией Split-Horizon политики и SandboxEgressProxying.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI и прямая зависимость от исполнителей инструментов EngineRuntime.
// CONTEXT: Модуль EngineSandbox (BrowserSandbox) пакета AgenticFactoryKit; управляет жизненным циклом эфемерных WKWebView-сессий.

package import Domain
package import Foundation
internal import WebKit

/// Реестр эфемерных сессий `HardenedWebViewSessionControlling`, синхронизирующий `Split-Horizon` политику
/// с `SandboxEgressProxying`, доставку карантинных артефактов и состояние `Human Handoff`.
@MainActor
package final class BrowserSessionRegistry {
    package typealias SessionFactory = @MainActor (
        _ sessionID: UUID,
        _ actorTag: AgentActorTag,
        _ initialHorizonMode: BrowserNetworkHorizonMode,
        _ proxyEndpoint: SandboxEgressProxyEndpoint?,
        _ artifactStore: any SessionArtifactStoring
    ) -> any HardenedWebViewSessionControlling

    private var sessionsByID: [UUID: any HardenedWebViewSessionControlling] = [:]
    private let egressProxyService: any SandboxEgressProxying?
    private let egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?
    private let artifactStore: any SessionArtifactStoring
    private let sessionFactory: SessionFactory

    package var onHandoffTriggered: ((UUID, BrowserHumanHandoffState) -> Void)?
    package var onArtifactProduced: ((UUID, AgentArtifactItem, AgentActorTag) -> Void)?
    package var onHostFactsUpdated: ((UUID, BrowserHostFactsSnapshot) -> Void)?
    package var onTelemetryUpdated: ((UUID, BrowserPageTelemetrySnapshot) -> Void)?

    package init(
        egressProxyService: any SandboxEgressProxying? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        dlpScrubber: OutputDLPScrubber = OutputDLPScrubber(),
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared,
        securityPolicyProvider: (@MainActor () -> ProjectSecurityPolicy)? = nil,
        downloadApprovalHandler: QuarantinedWebDownloadHandler.DownloadApprovalHandler? = nil,
        sessionFactory: SessionFactory? = nil
    ) {
        self.egressProxyService = egressProxyService
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.artifactStore = artifactStore
        self.sessionFactory = sessionFactory ?? { [egressProxyService] sessionID, actorTag, mode, endpoint, store in
            let authorizer: SandboxDomainAuthorizationHandler? = egressProxyService.map { proxy in
                { @Sendable domain, port in
                    await proxy.authorizeDomain(domain, port: port, sessionID: sessionID)
                }
            }
            return HardenedWebViewSessionController(
                sessionID: sessionID,
                actorTag: actorTag,
                initialHorizonMode: mode,
                proxyEndpoint: endpoint,
                domainAuthorizer: authorizer,
                artifactStore: store,
                dlpScrubber: dlpScrubber,
                auditLogger: auditLogger,
                securityPolicyProvider: securityPolicyProvider,
                downloadApprovalHandler: downloadApprovalHandler
            )
        }
    }

    package func session(for sessionID: UUID) -> (any HardenedWebViewSessionControlling)? {
        sessionsByID[sessionID]
    }

    package func hostFacts(for sessionID: UUID) -> BrowserHostFactsSnapshot? {
        sessionsByID[sessionID]?.hostFacts
    }

    /// Гарантирует существование эфемерной сессии при ручном открытии окна браузера пользователем.
    package func ensureSessionForUser(sessionID: UUID) async throws -> any HardenedWebViewSessionControlling {
        try await prepareSession(sessionID: sessionID, requestedHorizonMode: nil)
    }

    /// Создаёт или возвращает сессию браузера с применением актуального сетевого горизонта и
    /// `SandboxEgressProxyEndpoint`.
    package func prepareSession(
        sessionID: UUID,
        actorTag: AgentActorTag = .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
        requestedHorizonMode: BrowserNetworkHorizonMode? = nil
    ) async throws -> any HardenedWebViewSessionControlling {
        let existing = sessionsByID[sessionID]
        let targetMode = requestedHorizonMode ?? existing?.hostFacts.horizonMode ?? .externalWeb
        let endpoint = await synchronizeEgressProxy(for: targetMode, updatingSessionID: sessionID)

        if let existing {
            if let concrete = existing as? HardenedWebViewSessionController {
                concrete.updateProxyEndpoint(endpoint)
            }
            if existing.hostFacts.horizonMode != targetMode {
                try await existing.setHorizonMode(targetMode)
            }
            return existing
        }

        let created = sessionFactory(sessionID, actorTag, targetMode, endpoint, artifactStore)
        if let concrete = created as? HardenedWebViewSessionController {
            concrete.onArtifactProduced = { [weak self] item in
                self?.onArtifactProduced?(sessionID, item, actorTag)
            }
            concrete.onTelemetryUpdated = { [weak self] snapshot in
                self?.onTelemetryUpdated?(sessionID, snapshot)
            }
            concrete.onHostFactsUpdated = { [weak self] facts in
                self?.onHostFactsUpdated?(sessionID, facts)
            }
        }
        sessionsByID[sessionID] = created
        onHostFactsUpdated?(sessionID, created.hostFacts)
        return created
    }

    /// Уничтожает эфемерную сессию браузера, очищая временные staging-папки и синхронизируя разрешённые порты прокси.
    package func invalidateSession(_ sessionID: UUID) async {
        guard let removed = sessionsByID.removeValue(forKey: sessionID) else { return }
        removed.invalidate()
        try? FileManager.default.removeItem(at: SandboxTokens.browserUploadStagingDirectoryURL(sessionID: sessionID))
        try? FileManager.default.removeItem(at: SandboxTokens.browserDownloadStagingDirectoryURL(sessionID: sessionID))
        await refreshAllowedLoopbackPorts()
    }

    /// Уничтожает все активные эфемерные сессии браузера, освобождая `WKWebView` и staging-папки.
    package func invalidateAll() async {
        let sessionIDs = Array(sessionsByID.keys)
        for sessionID in sessionIDs {
            await invalidateSession(sessionID)
        }
    }

    package func notifyHostFactsChanged(sessionID: UUID, session: any HardenedWebViewSessionControlling) {
        onHostFactsUpdated?(sessionID, session.hostFacts)
    }

    package func notifyHandoffTriggered(
        sessionID: UUID,
        state: BrowserHumanHandoffState,
        session: any HardenedWebViewSessionControlling
    ) {
        onHostFactsUpdated?(sessionID, session.hostFacts)
        onHandoffTriggered?(sessionID, state)
    }

    package func notifyArtifactCaptured(sessionID: UUID, item: AgentArtifactItem, actorTag: AgentActorTag) {
        onArtifactProduced?(sessionID, item, actorTag)
    }

    private func synchronizeEgressProxy(
        for targetMode: BrowserNetworkHorizonMode,
        updatingSessionID: UUID
    ) async -> SandboxEgressProxyEndpoint? {
        var activePorts = Set<UInt16>()
        for (id, session) in sessionsByID where id != updatingSessionID {
            if case let .localDevPreview(port) = session.hostFacts.horizonMode {
                activePorts.insert(port)
            }
        }
        if case let .localDevPreview(port) = targetMode {
            activePorts.insert(port)
        }
        await egressProxyService?.updateAllowedLoopbackPorts(activePorts)

        guard targetMode == .externalWeb else { return nil }
        if let egressProxyEndpointProvider, let provided = await egressProxyEndpointProvider() {
            return provided
        }
        if let existing = await egressProxyService?.currentEndpoint(for: updatingSessionID) {
            return existing
        }
        return try? await egressProxyService?.start(for: updatingSessionID)
    }

    private func refreshAllowedLoopbackPorts() async {
        var activePorts = Set<UInt16>()
        for session in sessionsByID.values {
            if case let .localDevPreview(port) = session.hostFacts.horizonMode {
                activePorts.insert(port)
            }
        }
        await egressProxyService?.updateAllowedLoopbackPorts(activePorts)
    }
}

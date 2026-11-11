//
//  BrowserSessionRegistry.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Browser
//  Реестр изолированных эфемерных сессий браузера HardenedWebViewSessionControlling по sessionID с синхронизацией Split-Horizon политики и SandboxEgressProxying (con-runtime-hardened-browser AC-1, AC-3, AC-6, AC-7 / SRP / @MainActor / Sendable)
//

import Foundation
import WebKit

/// Реестр эфемерных сессий `HardenedWebViewSessionControlling`, синхронизирующий `Split-Horizon` политику
/// с `SandboxEgressProxying`, доставку карантинных артефактов и паузу `Human Handoff` (`AC-1`, `AC-3`, `AC-6`, `AC-7`).
@MainActor
public final class BrowserSessionRegistry: Sendable {
    public typealias SessionFactory = @MainActor (
        _ sessionID: UUID,
        _ actorTag: AgentActorTag,
        _ initialHorizonMode: BrowserNetworkHorizonMode,
        _ proxyEndpoint: SandboxEgressProxyEndpoint?,
        _ artifactStore: any SessionArtifactStoring
    ) -> any HardenedWebViewSessionControlling

    private var sessionsByID: [UUID: any HardenedWebViewSessionControlling] = [:]
    private let egressProxyService: (any SandboxEgressProxying)?
    private let egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?
    private let artifactStore: any SessionArtifactStoring
    private let sessionFactory: SessionFactory

    public var onHandoffTriggered: ((UUID, BrowserHumanHandoffState) -> Void)?
    public var onArtifactProduced: ((UUID, AgentArtifactItem, AgentActorTag) -> Void)?
    public var onHostFactsUpdated: ((UUID, BrowserHostFactsSnapshot) -> Void)?

    public init(
        egressProxyService: (any SandboxEgressProxying)? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        sessionFactory: SessionFactory? = nil
    ) {
        self.egressProxyService = egressProxyService
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.artifactStore = artifactStore
        self.sessionFactory = sessionFactory ?? { sessionID, actorTag, mode, endpoint, store in
            HardenedWebViewSessionController(
                sessionID: sessionID,
                actorTag: actorTag,
                initialHorizonMode: mode,
                proxyEndpoint: endpoint,
                artifactStore: store
            )
        }
    }

    public func session(for sessionID: UUID) -> (any HardenedWebViewSessionControlling)? {
        sessionsByID[sessionID]
    }

    public func webViewSession(for sessionID: UUID) -> (any HardenedWebViewProviding)? {
        sessionsByID[sessionID] as? any HardenedWebViewProviding
    }

    public func hostFacts(for sessionID: UUID) -> BrowserHostFactsSnapshot? {
        sessionsByID[sessionID]?.hostFacts
    }

    /// Создаёт или возвращает сессию браузера с применением актуального сетевого горизонта и `SandboxEgressProxyEndpoint` (`AC-3`).
    public func prepareSession(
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
        }
        sessionsByID[sessionID] = created
        onHostFactsUpdated?(sessionID, created.hostFacts)
        return created
    }

    /// Уничтожает эфемерную сессию браузера, очищая временные staging-папки и синхронизируя разрешённые порты прокси.
    public func invalidateSession(_ sessionID: UUID) async {
        guard let removed = sessionsByID.removeValue(forKey: sessionID) else { return }
        if let webViewProvider = removed as? any HardenedWebViewProviding {
            webViewProvider.webView.stopLoading()
        }
        try? FileManager.default.removeItem(at: SandboxTokens.browserUploadStagingDirectoryURL(sessionID: sessionID))
        try? FileManager.default.removeItem(at: SandboxTokens.browserDownloadStagingDirectoryURL(sessionID: sessionID))
        await refreshAllowedLoopbackPorts()
    }

    nonisolated public func makeToolExecutors(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> [any AgentToolExecuting] {
        [
            BrowserNavigateToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserSnapshotToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserActToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserScreenshotToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider)
        ]
    }

    public func notifyHostFactsChanged(sessionID: UUID, session: any HardenedWebViewSessionControlling) {
        onHostFactsUpdated?(sessionID, session.hostFacts)
    }

    public func notifyHandoffTriggered(
        sessionID: UUID,
        state: BrowserHumanHandoffState,
        session: any HardenedWebViewSessionControlling
    ) {
        onHostFactsUpdated?(sessionID, session.hostFacts)
        onHandoffTriggered?(sessionID, state)
    }

    public func notifyArtifactCaptured(sessionID: UUID, item: AgentArtifactItem, actorTag: AgentActorTag) {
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
        if let existing = await egressProxyService?.currentEndpoint() {
            return existing
        }
        return try? await egressProxyService?.start()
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

// ABOUTME: AppComposition/RuntimeEventStreamBinder.swift
// ROLE: Реактивный транслятор событий AgentEventBus (включая хуки и жизненный цикл субагентов) в сторы WorkbenchStateContainer.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и утечки неконтролируемых фоновых Task.
// CONTEXT: Поддерживает живую синхронизацию ленты чата, диагностики, контроля версий и пульта Pipeline при переключении сессий и стриминге.

package import Foundation
package import PresentationState
import Domain
import EngineRuntime
import EngineSandbox

/// Координирует подписку на `AgentEventBus`, обратные вызовы браузера/песочницы и смену выбранной сессии.
package final class RuntimeEventStreamBinder {
    private enum TimingNumbers {
        static let hookPulseMilliseconds: Int = 1200
        static let contextQueryPulseMilliseconds: Int = 1500
        static let contextGraphRefreshDebounceMilliseconds: Int = 600
    }

    private enum Tokens {
        static let hookPulseDuration: Duration = .milliseconds(TimingNumbers.hookPulseMilliseconds)
        static let contextQueryPulseDuration: Duration = .milliseconds(TimingNumbers.contextQueryPulseMilliseconds)
        static let contextGraphRefreshDebounce: Duration = .milliseconds(TimingNumbers
            .contextGraphRefreshDebounceMilliseconds)
    }

    private let services: RuntimeServiceGraph
    private unowned let workbench: WorkbenchStateContainer
    private var eventStreamTask: Task<Void, Never>?
    private var contextPulseStreamTask: Task<Void, Never>?
    private var modelRateLimitStreamTask: Task<Void, Never>?
    private var securityAuditStreamTask: Task<Void, Never>?
    private var sessionReloadTask: Task<Void, Never>?
    private var hookPulseResetTasksBySessionID: [UUID: Task<Void, Never>] = [:]
    private var contextPulseResetTasksByNodeID: [String: Task<Void, Never>] = [:]
    private var contextGraphRefreshTask: Task<Void, Never>?

    package init(
        services: RuntimeServiceGraph,
        workbench: WorkbenchStateContainer
    ) {
        self.services = services
        self.workbench = workbench
    }

    /// Активирует подписку на шину событий `AgentEventBus`, эскалации безопасности и выбор сессии.
    package func start() {
        stop()
        bindCallbacks()
        startStreams()
    }

    private func bindCallbacks() {
        workbench.projects.onSessionSelected = { [weak self] sessionID in
            self?.handleSessionSelectionChanged(sessionID)
        }

        services.browserSessionRegistry.onHostFactsUpdated = { [weak self] sessionID, facts in
            guard let self, self.workbench.projects.selectedSessionID == sessionID else { return }
            self.workbench.diagnostics.applyBrowserHostFacts(facts)
        }
        services.browserSessionRegistry.onTelemetryUpdated = { [weak self] sessionID, telemetry in
            guard let self, self.workbench.projects.selectedSessionID == sessionID else { return }
            self.workbench.diagnostics.applyBrowserPageTelemetry(telemetry)
        }
        services.browserSessionRegistry.onArtifactProduced = { [weak self] sessionID, item, _ in
            guard let self, self.workbench.projects.selectedSessionID == sessionID else { return }
            self.workbench.diagnostics.upsertArtifact(item)
        }
        services.browserSessionRegistry.onHandoffTriggered = { [weak self] sessionID, _ in
            guard let self, self.workbench.projects.selectedSessionID == sessionID else { return }
            self.workbench.modalRouter.present(.browserTakeover(sessionID: sessionID))
        }

        services.escalationBridge.onCommandEscalation = { [weak self] request in
            guard let self else { return .deny }
            return await withCheckedContinuation { continuation in
                self.workbench.modalRouter.enqueueEscalation(.mcp(request)) { resolution in
                    continuation.resume(returning: resolution)
                }
            }
        }
        services.escalationBridge.onMCPServerEscalation = { [weak self] request in
            guard let self else { return false }
            let resolution = await withCheckedContinuation { continuation in
                self.workbench.modalRouter.enqueueEscalation(.mcp(request)) { decision in
                    continuation.resume(returning: decision)
                }
            }
            return resolution.isApproved
        }
        services.escalationBridge.onShadowDeltaStaged = { [weak self] delta in
            guard let self else { return }
            self.services.stagedShadowDeltasByID[delta.id] = delta
            if self.workbench.projects.selectedSessionID == delta.sessionID {
                self.workbench.modalRouter.present(.shadowDryRunReview(sessionID: delta.sessionID))
            }
        }
    }

    private func startStreams() {
        let stream = services.eventBus.subscribe()
        eventStreamTask = Task { [weak self] in
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                await self.routeSessionEvent(event)
            }
        }

        let pulseStream = services.eventBus.subscribeContextQueryPulses()
        contextPulseStreamTask = Task { [weak self] in
            for await pulse in pulseStream {
                guard !Task.isCancelled, let self else { break }
                self.handleContextQueryPulse(pulse)
            }
        }

        let rateLimitStream = services.eventBus.subscribeModelRateLimits()
        modelRateLimitStreamTask = Task { [weak self] in
            for await snapshot in rateLimitStream {
                guard !Task.isCancelled, let self else { break }
                self.workbench.orchestration.applyModelRateLimit(snapshot)
            }
        }

        let auditStream = services.auditLogger.observeEvents()
        securityAuditStreamTask = Task { [weak self] in
            for await auditEvent in auditStream {
                guard !Task.isCancelled, let self else { break }
                self.handleSecurityAuditEvent(auditEvent)
            }
        }
    }

    private func handleSecurityAuditEvent(_ auditEvent: SecurityAuditEvent) {
        if let eventSessionID = auditEvent.sessionID {
            workbench.chatSession.recordBlockedSecurityEvent(
                kind: auditEvent.kind,
                sessionID: eventSessionID
            )
            if let tier = auditEvent.tier {
                let current = workbench.chatSession.liveStateBySessionID[eventSessionID]?
                    .activeSandboxContourBadge ?? .initial
                workbench.chatSession.updateSandboxContourBadge(
                    ActiveSandboxContourBadge(
                        tier: tier,
                        isShadowDryRunActive: current.isShadowDryRunActive,
                        blockedThreatsCount: current.blockedThreatsCount,
                        latestEventKind: current.latestEventKind
                    ),
                    sessionID: eventSessionID
                )
            }
            guard workbench.projects.selectedSessionID == eventSessionID else { return }
        } else {
            workbench.chatSession.recordBlockedSecurityEvent(kind: auditEvent.kind)
        }
        workbench.diagnostics.appendSecurityAuditEvent(auditEvent)
    }

    /// Останавливает фоновое чтение потока `AgentEventBus` и отменяет незавершённую перезагрузку сессии.
    package func stop() {
        eventStreamTask?.cancel()
        eventStreamTask = nil
        contextPulseStreamTask?.cancel()
        contextPulseStreamTask = nil
        modelRateLimitStreamTask?.cancel()
        modelRateLimitStreamTask = nil
        securityAuditStreamTask?.cancel()
        securityAuditStreamTask = nil
        sessionReloadTask?.cancel()
        sessionReloadTask = nil
        for task in hookPulseResetTasksBySessionID.values {
            task.cancel()
        }
        hookPulseResetTasksBySessionID.removeAll()
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = nil
        for task in contextPulseResetTasksByNodeID.values {
            task.cancel()
        }
        contextPulseResetTasksByNodeID.removeAll()
        workbench.projects.onSessionSelected = nil
        services.browserSessionRegistry.onHostFactsUpdated = nil
        services.browserSessionRegistry.onTelemetryUpdated = nil
        services.browserSessionRegistry.onArtifactProduced = nil
        services.browserSessionRegistry.onHandoffTriggered = nil
        services.escalationBridge.onCommandEscalation = nil
        services.escalationBridge.onMCPServerEscalation = nil
        services.escalationBridge.onShadowDeltaStaged = nil
    }

    /// Запускает асинхронную перезагрузку контекста при переключении выбранной сессии в `ProjectsStore`.
    package func handleSessionSelectionChanged(_ sessionID: UUID?) {
        services.profileStore.lastActiveSessionID = sessionID
        sessionReloadTask?.cancel()
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = nil
        for task in contextPulseResetTasksByNodeID.values {
            task.cancel()
        }
        contextPulseResetTasksByNodeID.removeAll()

        let previousSessionID = workbench.promptComposer.activeSessionID ?? workbench.chatSession.activeSessionID
        let defaultPermissionMode = workbench.projects.sessions
            .first(where: { $0.sessionID == sessionID })?.workspaceSnapshot?.localPermissionMode ?? .defaultValue
        workbench.promptComposer.switchSession(
            from: previousSessionID,
            to: sessionID,
            defaultPermissionMode: defaultPermissionMode
        )

        guard let sessionID else {
            sessionReloadTask = nil
            workbench.chatSession.clearActiveSession()
            workbench.orchestration.clearActiveSession()
            workbench.sourceControl.clearActiveSession()
            workbench.diagnostics.clearActiveSession()
            return
        }

        workbench.orchestration.resetTelemetrySelections(resetSessionCounters: true)
        sessionReloadTask = Task { [weak self] in
            await self?.reloadSessionNow(sessionID)
        }
    }

    /// Запускает фоновую предзагрузку глобальной оркестрации и автодополнения при отсутствии активных сессий.
    package func scheduleIdleCatalogHydration() {
        sessionReloadTask?.cancel()
        sessionReloadTask = Task { [weak self] in
            guard let self else { return }
            await self.workbench.orchestration.loadOrchestration(for: nil)
            guard !Task.isCancelled else { return }
            await self.workbench.promptComposer.loadAutocompleteCatalogs(for: nil)
        }
    }

    /// Дожидается завершения текущей фоновой задачи гидратации сессии.
    package func waitForPendingSessionReload() async {
        await sessionReloadTask?.value
    }

    /// Детерминированно загружает сторы рабочей среды без повторного сканирования графа и Харнесса.
    package func reloadSessionNow(_ sessionID: UUID) async {
        if let manifest = await services.resolveManifest(
               for: sessionID,
               fallbackSessions: workbench.projects.sessions
           ),
           let cleanedPreviousSessionID = await services.ensureSessionBootstrapped(manifest) {
            workbench.projects.removeCleanedEmptySession(id: cleanedPreviousSessionID)
        }
        guard !Task.isCancelled else { return }

        async let timelineLoad: Void = workbench.chatSession.loadTimeline(sessionID: sessionID)
        async let diagnosticsLoad: Void = workbench.diagnostics.loadDiagnostics(sessionID: sessionID)
        async let sourceControlLoad: Void = workbench.sourceControl.scanChanges(sessionID: sessionID)
        async let orchestrationLoad: Void = workbench.orchestration.loadOrchestration(for: sessionID)

        _ = await (timelineLoad, diagnosticsLoad, sourceControlLoad, orchestrationLoad)
        guard !Task.isCancelled else { return }

        await workbench.promptComposer.loadAutocompleteCatalogs(for: sessionID)
        let isMicroVMReady = await services.ociImageManager.currentStatus().isReady
        guard !Task.isCancelled, workbench.projects.selectedSessionID == sessionID else { return }
        let activeTier: SandboxTier = switch services.profileStore.sandboxRoutingPolicy {
        case .preferMicroVM:
            isMicroVMReady ? .microVMContainer : .seatbeltProcess
        case .autoHybrid, .seatbeltOnly:
            .seatbeltProcess
        }
        let liveState = workbench.chatSession.liveStateBySessionID[sessionID] ?? .idle
        let currentBadge = liveState.activeSandboxContourBadge
        workbench.chatSession.updateSandboxContourBadge(
            ActiveSandboxContourBadge(
                tier: activeTier,
                isShadowDryRunActive: currentBadge.isShadowDryRunActive,
                blockedThreatsCount: liveState.blockedSecurityEventsCount,
                latestEventKind: currentBadge.latestEventKind
            ),
            sessionID: sessionID
        )
    }

    // MARK: - Маршрутизация доменных событий шины

    private func routeSessionEvent(_ event: AgentSessionEvent) async {
        let activeSessionID = workbench.projects.selectedSessionID

        if activeSessionID == event.sessionID {
            workbench.chatSession.applySessionEvent(event)
            workbench.chatSession.applyLiveActivitySignal(from: event)
            applyEventSideEffectsToActiveStores(event)
        } else {
            workbench.chatSession.applyLiveActivitySignal(from: event)
            if let refreshed = try? await services.sessionEventStore.loadManifest(sessionID: event.sessionID) {
                workbench.projects.upsertSessionManifest(refreshed)
            }
        }
    }

    private func applyEventSideEffectsToActiveStores(_ event: AgentSessionEvent) {
        switch event.payload {
        case let .logEmitted(record):
            workbench.diagnostics.appendLog(record)
        case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
            workbench.diagnostics.upsertArtifact(
                AgentArtifactItem(
                    id: event.id,
                    fileName: fileName,
                    kind: kind,
                    timestamp: event.timestamp,
                    actorTag: event.actorTag,
                    artifactFilePath: artifactFilePath ?? "",
                    byteCount: byteCount,
                    sha256Hex: sha256Hex
                )
            )
        case let .artifactRemoved(fileName, kind):
            workbench.diagnostics.removeArtifact(fileName: fileName, kind: kind)
        case .fileChanged:
            handleFileChangedEvent(event)
        case let .hookExecuted(decision, _) where decision.shouldDisplayInChatTimeline:
            var activity = workbench.orchestration.liveActivity(for: event.sessionID)
            activity.activeHarnessCategories.insert(.hooks)
            workbench.orchestration.applyLiveActivity(activity, for: event.sessionID)
            scheduleHookPulseReset(for: event.sessionID)
        case let .subagentStateChanged(state, resetMemory):
            handleSubagentStateChanged(event, state: state, resetMemory: resetMemory)
        default:
            break
        }
    }

    private func handleFileChangedEvent(_ event: AgentSessionEvent) {
        guard case let .fileChanged(
            directoryPath, fileName, kind, addedLines, deletedLines
        ) = event.payload else { return }
        let rootPath = workbench.projects.selectedSession?.authority.rootDirectoryURL.path ?? ""
        workbench.sourceControl.upsertChangedFile(
            AgentChangedFileItem(
                id: event.id,
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: rootPath
            )
        )
        scheduleDebouncedContextGraphRefresh(for: event.sessionID)
    }

    private func handleSubagentStateChanged(
        _ event: AgentSessionEvent,
        state: SubagentLifecycleState,
        resetMemory: Bool
    ) {
        workbench.orchestration.applySubagentLifecycle(
            state,
            for: event.actorTag,
            resetMemory: resetMemory
        )
        if state == .working {
            workbench.chatSession.setActorThinking(
                actorTag: event.actorTag,
                moduleSlot: .thinking,
                sessionID: event.sessionID
            )
        } else {
            workbench.chatSession.clearActorThinking(for: event.actorTag, sessionID: event.sessionID)
            var activity = workbench.orchestration.liveActivity(for: event.sessionID)
            activity.clearActiveModule(for: event.actorTag)
            workbench.orchestration.applyLiveActivity(activity, for: event.sessionID)
        }
        if state == .working,
           let workingContext = services.turnOrchestrator.subagentContextTracker.snapshotsBySubagent(
               sessionID: event.sessionID,
               declaredAgents: [event.actorTag]
           )[event.actorTag] {
            workbench.orchestration.applySubagentContext(workingContext, for: event.actorTag)
        }
    }

    private func scheduleHookPulseReset(for sessionID: UUID) {
        hookPulseResetTasksBySessionID[sessionID]?.cancel()
        hookPulseResetTasksBySessionID[sessionID] = Task { [weak self] in
            try? await Task.sleep(for: Tokens.hookPulseDuration)
            guard !Task.isCancelled, let self else { return }
            var activity = self.workbench.orchestration.liveActivity(for: sessionID)
            activity.activeHarnessCategories.remove(.hooks)
            self.workbench.orchestration.applyLiveActivity(activity, for: sessionID)
            self.hookPulseResetTasksBySessionID.removeValue(forKey: sessionID)
        }
    }

    private func handleContextQueryPulse(_ pulse: ContextGraphQueryPulseEvent) {
        guard workbench.projects.selectedSessionID == pulse.sessionID else { return }
        workbench.orchestration.recordContextGraphNodeAccess(
            nodeID: pulse.nodeID,
            actorTag: pulse.actorTag
        )
        contextPulseResetTasksByNodeID[pulse.nodeID]?.cancel()
        contextPulseResetTasksByNodeID[pulse.nodeID] = Task { [weak self] in
            try? await Task.sleep(for: Tokens.contextQueryPulseDuration)
            guard !Task.isCancelled, let self else { return }
            self.workbench.orchestration.clearActiveContextGraphPulse(nodeID: pulse.nodeID)
            self.contextPulseResetTasksByNodeID.removeValue(forKey: pulse.nodeID)
        }
    }

    package func scheduleDebouncedContextGraphRefresh(for sessionID: UUID?) {
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: Tokens.contextGraphRefreshDebounce)
            guard !Task.isCancelled, let self, self.workbench.projects.selectedSessionID == sessionID else { return }
            await self.workbench.orchestration.refreshContextGraph()
        }
    }
}

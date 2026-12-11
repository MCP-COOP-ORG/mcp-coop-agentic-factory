// ABOUTME: AppComposition/RuntimeEventStreamBinder.swift
// ROLE: Реактивный транслятор единого потока RuntimeDomainEvent (AgentEventBus) в WorkbenchEventDispatcher и координатор смены сессии.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и утечки неконтролируемых фоновых Task.
// CONTEXT: Поддерживает живую синхронизацию ленты чата, диагностики, контроля версий и пульта Pipeline при переключении сессий и стриминге.

package import Foundation
package import PresentationState
import Domain
import EngineRuntime
import EngineSandbox

/// Координирует единую подписку на `AgentEventBus.subscribeDomainEvents()`, обратные вызовы браузера/песочницы и смену
/// выбранной сессии.
package final class RuntimeEventStreamBinder {
    private enum TimingNumbers {
        static let contextGraphRefreshDebounceMilliseconds: Int = 600
        static let telemetryRefreshDebounceMilliseconds: Int = 300
        static let backgroundManifestDebounceMilliseconds: Int = 300
    }

    private enum Tokens {
        static let contextGraphRefreshDebounce: Duration = .milliseconds(TimingNumbers
            .contextGraphRefreshDebounceMilliseconds)
        static let telemetryRefreshDebounce: Duration = .milliseconds(TimingNumbers
            .telemetryRefreshDebounceMilliseconds)
        static let backgroundManifestDebounce: Duration = .milliseconds(TimingNumbers
            .backgroundManifestDebounceMilliseconds)
    }

    private let services: RuntimeServiceGraph
    private weak var workbench: WorkbenchStateContainer?
    private var domainEventStreamTask: Task<Void, Never>?
    private var deltaBatcher: RuntimeDeltaBatcher?
    private var sessionReloadTask: Task<Void, Never>?
    private var contextGraphRefreshTask: Task<Void, Never>?
    private var telemetryRefreshTasksBySessionID: [UUID: Task<Void, Never>] = [:]
    private var backgroundManifestTasksBySessionID: [UUID: Task<Void, Never>] = [:]
    private var evalCaptureTasksByID: [UUID: Task<Void, Never>] = [:]
    private var lessonAdmissionTasksByID: [UUID: Task<Void, Never>] = [:]

    package init(
        services: RuntimeServiceGraph,
        workbench: WorkbenchStateContainer
    ) {
        self.services = services
        self.workbench = workbench
    }

    /// Активирует единую подписку на шину доменных событий `AgentEventBus`, эскалации безопасности и выбор сессии.
    package func start() {
        stop()
        bindCallbacks()
        startDomainEventStream()
    }

    private func bindCallbacks() {
        guard let workbench else { return }
        workbench.projects.onSessionSelected = { [weak self] sessionID in
            self?.handleSessionSelectionChanged(sessionID)
        }

        workbench.dispatcher.onBackgroundSessionEvent = { [weak self] event in
            self?.scheduleDebouncedBackgroundManifestRefresh(for: event.sessionID)
        }
        workbench.dispatcher.onFileChanged = { [weak self] sessionID in
            self?.scheduleDebouncedContextGraphRefresh(for: sessionID)
        }
        workbench.dispatcher.onSubagentWorking = { [weak self] sessionID, actorTag in
            guard let self,
                  let workbench = self.workbench,
                  let workingContext = self.services.turnOrchestrator.subagentContextTracker.snapshotsBySubagent(
                      sessionID: sessionID,
                      declaredAgents: [actorTag]
                  )[actorTag] else {
                return
            }
            workbench.orchestration.applySubagentContext(workingContext, for: actorTag)
        }
        workbench.dispatcher.onTelemetryUpdated = { [weak self] sessionID, _ in
            self?.scheduleDebouncedTelemetryRefresh(for: sessionID)
        }
        workbench.dispatcher.onLessonCandidateProposed = { [weak self] sessionID, candidate in
            self?.scheduleLessonCandidateAdmission(sessionID: sessionID, candidate: candidate)
        }

        bindBrowserAndEscalationCallbacks()
    }

    private func bindBrowserAndEscalationCallbacks() {
        services.browserSessionRegistry.onHostFactsUpdated = { [weak self] sessionID, facts in
            guard let workbench = self?.workbench, workbench.projects.selectedSessionID == sessionID else { return }
            workbench.browserSession.applyBrowserHostFacts(facts)
        }
        services.browserSessionRegistry.onTelemetryUpdated = { [weak self] sessionID, telemetry in
            guard let workbench = self?.workbench, workbench.projects.selectedSessionID == sessionID else { return }
            workbench.browserSession.applyBrowserPageTelemetry(telemetry)
        }
        services.browserSessionRegistry.onArtifactProduced = { [weak self] sessionID, item, _ in
            guard let workbench = self?.workbench, workbench.projects.selectedSessionID == sessionID else { return }
            workbench.diagnostics.upsertArtifact(item)
        }
        services.browserSessionRegistry.onHandoffTriggered = { [weak self] sessionID, _ in
            guard let workbench = self?.workbench, workbench.projects.selectedSessionID == sessionID else { return }
            workbench.modalRouter.present(.browserTakeover(sessionID: sessionID))
        }

        services.escalationBridge.onCommandEscalation = { [weak self] request in
            guard let self else { return .deny }
            return await self.resolveMCPEscalation(request)
        }
        services.escalationBridge.onMCPServerEscalation = { [weak self] request in
            guard let self else { return false }
            let resolution = await self.resolveMCPEscalation(request)
            return resolution.isApproved
        }
        services.escalationBridge.onShadowDeltaStaged = { [weak self] delta in
            guard let self else { return }
            self.services.stagedShadowDeltasByID[delta.id] = delta
            if let workbench = self.workbench, workbench.projects.selectedSessionID == delta.sessionID {
                workbench.modalRouter.present(.shadowDryRunReview(sessionID: delta.sessionID))
            }
        }
    }

    private func resolveMCPEscalation(_ request: MCPUserEscalationRequest) async -> AgentEscalationResolution {
        let requestID = request.id
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(returning: .deny)
                    return
                }
                guard let workbench = self.workbench else {
                    continuation.resume(returning: .deny)
                    return
                }
                workbench.modalRouter.enqueueEscalation(.mcp(request)) { resolution in
                    continuation.resume(returning: resolution)
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.workbench?.modalRouter.cancelEscalation(id: requestID, defaultResolution: .deny)
            }
        }
    }

    private func startDomainEventStream() {
        let stream = services.eventBus.subscribeDomainEvents()
        let goldenStore = services.evalGoldenCaseStore
        let batcher = RuntimeDeltaBatcher { [weak self] batch in
            guard let self, let workbench = self.workbench else { return }
            for event in batch {
                workbench.dispatcher.reduce(event)
            }
            let evalCandidates = Self.extractEvalCandidates(from: batch)
            if !evalCandidates.isEmpty {
                self.scheduleEvalCapture(evalCandidates, store: goldenStore)
            }
        }
        deltaBatcher = batcher
        domainEventStreamTask = Task.detached {
            await batcher.run(stream: stream)
        }
    }

    private func scheduleEvalCapture(
        _ candidates: [EvalGoldenCase],
        store: EvalGoldenCaseStore
    ) {
        let taskID = UUID()
        evalCaptureTasksByID[taskID] = Task { [weak self] in
            await Self.captureEvalCandidatesOffMainActor(candidates, store: store)
            self?.evalCaptureTasksByID.removeValue(forKey: taskID)
        }
    }

    private nonisolated static func extractEvalCandidates(
        from batch: [RuntimeDomainEvent]
    ) -> [EvalGoldenCase] {
        var candidates: [EvalGoldenCase] = []
        for event in batch {
            guard case let .sessionEvent(sessionEvent) = event else { continue }
            if let candidate = buildEvalCandidate(from: sessionEvent) {
                candidates.append(candidate)
            }
        }
        return candidates
    }

    private nonisolated static func buildEvalCandidate(
        from event: AgentSessionEvent
    ) -> EvalGoldenCase? {
        guard case let .logEmitted(record) = event.payload,
              let origin = classifyEvalOrigin(for: record) else { return nil }
        let detailText = record.details ?? record.message
        return EvalGoldenCase(
            origin: origin,
            createdAt: record.timestamp,
            metadata: EvalGoldenCaseMetadata(
                sessionID: event.sessionID,
                turnID: record.turnID,
                modelIdentifier: nil
            ),
            promptSummary: record.message,
            diagnosticSummary: "[\(record.actorTag.code)] \(detailText)"
        )
    }

    private nonisolated static func classifyEvalOrigin(
        for record: AgentRuntimeLogRecord
    ) -> EvalCaseOrigin? {
        let combined = "\(record.message) \(record.details ?? "")".lowercased()
        let isSchemaIndicator = isToolSchemaErrorIndicator(combined)
        if let code = record.diagnosticCode {
            switch code {
            case .changesFileReverted, .changesAllFilesReverted:
                return .undo
            case .toolFailed:
                return isSchemaIndicator ? .toolSchemaError : nil
            default:
                break
            }
        }
        guard record.level == .warning || record.level == .error else { return nil }
        if combined.contains("foreman") || combined.contains("abort_and_replan") {
            return .foremanLoop
        }
        if isSchemaIndicator {
            return .toolSchemaError
        }
        return nil
    }

    private nonisolated static func isToolSchemaErrorIndicator(_ lowercasedText: String) -> Bool {
        let indicators = [
            "schema",
            "invalid_arguments",
            "invalid_tool_arguments",
            "argument",
            "parameter",
            "json",
            "parse",
            "decode"
        ]
        return indicators.contains { lowercasedText.contains($0) }
    }

    @concurrent
    private nonisolated static func captureEvalCandidatesOffMainActor(
        _ candidates: [EvalGoldenCase],
        store: EvalGoldenCaseStore
    ) async {
        guard await store.isAutoCaptureEnabled() else { return }
        for candidate in candidates {
            _ = try? await store.append(candidate)
        }
    }

    /// Останавливает фоновое чтение единого потока `AgentEventBus` и отменяет незавершённую перезагрузку сессии.
    package func stop() {
        domainEventStreamTask?.cancel()
        domainEventStreamTask = nil
        let activeBatcher = deltaBatcher
        deltaBatcher = nil
        if let activeBatcher {
            Task.detached {
                await activeBatcher.cancel()
            }
        }
        sessionReloadTask?.cancel()
        sessionReloadTask = nil
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = nil
        for task in telemetryRefreshTasksBySessionID.values {
            task.cancel()
        }
        telemetryRefreshTasksBySessionID.removeAll()
        for task in backgroundManifestTasksBySessionID.values {
            task.cancel()
        }
        backgroundManifestTasksBySessionID.removeAll()
        for task in evalCaptureTasksByID.values {
            task.cancel()
        }
        evalCaptureTasksByID.removeAll()
        for task in lessonAdmissionTasksByID.values {
            task.cancel()
        }
        lessonAdmissionTasksByID.removeAll()
        workbench?.dispatcher.cancelPendingPulseTasks()
        workbench?.modalRouter.cancelAllEscalations()
        workbench?.dispatcher.onBackgroundSessionEvent = nil
        workbench?.dispatcher.onFileChanged = nil
        workbench?.dispatcher.onSubagentWorking = nil
        workbench?.dispatcher.onTelemetryUpdated = nil
        workbench?.dispatcher.onLessonCandidateProposed = nil
        workbench?.projects.onSessionSelected = nil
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
        guard let workbench else { return }
        workbench.context.selectSession(
            sessionID,
            projectID: workbench.projects.pendingNewChatProjectID ?? workbench.projects.activeProjectID
        )
        sessionReloadTask?.cancel()
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = nil

        let previousSessionID = workbench.promptComposer.activeSessionID ?? workbench.chatSession.activeSessionID
        let selectedSession = workbench.projects.sessions.first(where: { $0.sessionID == sessionID })
        let defaultPermissionMode = selectedSession?.workspaceSnapshot?.localPermissionMode ?? .defaultValue
        let isProjectWorkspace: Bool = if let selectedSession {
            !selectedSession.authority.mode.isScratch
        } else {
            (workbench.projects.pendingNewChatProjectID ?? workbench.projects.activeProjectID) != nil
        }
        workbench.promptComposer.setProjectWorkspaceActive(isProjectWorkspace)
        workbench.promptComposer.switchSession(
            from: previousSessionID,
            to: sessionID,
            defaultPermissionMode: defaultPermissionMode
        )

        guard let sessionID else {
            workbench.chatSession.clearActiveSession()
            workbench.orchestration.clearActiveSession()
            workbench.sourceControl.clearActiveSession()
            workbench.diagnostics.clearActiveSession()
            workbench.browserSession.clearActiveSession()
            scheduleIdleCatalogHydration()
            return
        }

        workbench.chatSession.prepareForSessionSwitch(sessionID)
        workbench.orchestration.resetTelemetrySelections(resetSessionCounters: true)
        sessionReloadTask = Task { [weak self] in
            await self?.reloadSessionNow(sessionID)
        }
    }

    /// Запускает фоновую предзагрузку глобальной оркестрации и автодополнения при отсутствии активных сессий.
    package func scheduleIdleCatalogHydration() {
        sessionReloadTask?.cancel()
        sessionReloadTask = Task { [weak self] in
            guard let workbench = self?.workbench else { return }
            await workbench.orchestration.loadOrchestration(for: nil)
            guard !Task.isCancelled else { return }
            await workbench.orchestration.refreshProjectLessons()
            guard !Task.isCancelled else { return }
            await workbench.promptComposer.loadAutocompleteCatalogs(for: nil)
        }
    }

    /// Дожидается завершения текущей фоновой задачи гидратации сессии.
    package func waitForPendingSessionReload() async {
        await sessionReloadTask?.value
    }

    /// Детерминированно загружает сторы рабочей среды без повторного сканирования графа и Харнесса.
    package func reloadSessionNow(_ sessionID: UUID) async {
        guard let workbench else { return }
        if let manifest = await services.resolveManifest(
            for: sessionID,
            fallbackSessions: workbench.projects.sessions
        ) {
            workbench.promptComposer.setProjectWorkspaceActive(!manifest.authority.mode.isScratch)
            if let cleanedPreviousSessionID = await services.ensureSessionBootstrapped(manifest) {
                workbench.projects.removeCleanedEmptySession(id: cleanedPreviousSessionID)
            }
        }
        guard !Task.isCancelled else { return }

        async let timelineLoad: Void = workbench.chatSession.loadTimeline(sessionID: sessionID)
        async let diagnosticsLoad: Void = workbench.diagnostics.loadDiagnostics(sessionID: sessionID)
        async let sourceControlLoad: Void = workbench.sourceControl.scanChanges(sessionID: sessionID)
        async let orchestrationLoad: Void = workbench.orchestration.loadOrchestration(for: sessionID)

        _ = await (timelineLoad, diagnosticsLoad, sourceControlLoad, orchestrationLoad)
        guard !Task.isCancelled else { return }
        await workbench.orchestration.refreshProjectLessons()
        guard !Task.isCancelled else { return }
        workbench.browserSession.activateSession(
            sessionID,
            hostFacts: services.browserSessionRegistry.hostFacts(for: sessionID)
        )

        await workbench.promptComposer.loadAutocompleteCatalogs(for: sessionID)
    }

    package func scheduleDebouncedContextGraphRefresh(for sessionID: UUID?) {
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: Tokens.contextGraphRefreshDebounce)
            guard !Task.isCancelled,
                  let workbench = self?.workbench,
                  workbench.projects.selectedSessionID == sessionID else { return }
            await workbench.orchestration.refreshContextGraph()
        }
    }

    private func scheduleDebouncedTelemetryRefresh(for sessionID: UUID) {
        telemetryRefreshTasksBySessionID[sessionID]?.cancel()
        telemetryRefreshTasksBySessionID[sessionID] = Task { [weak self] in
            try? await Task.sleep(for: Tokens.telemetryRefreshDebounce)
            guard !Task.isCancelled, let self else { return }
            self.telemetryRefreshTasksBySessionID.removeValue(forKey: sessionID)
            let snapshots = await self.services.kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
            guard !Task.isCancelled, let workbench = self.workbench else { return }
            for snapshot in snapshots.values {
                workbench.orchestration.applyTelemetry(snapshot, for: sessionID)
            }
        }
    }

    private func scheduleDebouncedBackgroundManifestRefresh(for sessionID: UUID) {
        backgroundManifestTasksBySessionID[sessionID]?.cancel()
        backgroundManifestTasksBySessionID[sessionID] = Task { [weak self] in
            try? await Task.sleep(for: Tokens.backgroundManifestDebounce)
            guard !Task.isCancelled, let self else { return }
            self.backgroundManifestTasksBySessionID.removeValue(forKey: sessionID)
            guard let refreshed = try? await self.services.sessionEventStore.loadManifest(
                sessionID: sessionID
            ), !Task.isCancelled else {
                return
            }
            self.workbench?.projects.upsertSessionManifest(refreshed)
        }
    }

    private func scheduleLessonCandidateAdmission(sessionID: UUID, candidate: ProjectLessonRecord) {
        let fallbackSessions = workbench?.projects.sessions ?? []
        let activeProjectID = workbench?.projects.activeProjectID
        let fallbackProject = activeProjectID.flatMap { id in
            workbench?.projects.projects.first { $0.id == id }
        }
        let taskID = UUID()
        lessonAdmissionTasksByID[taskID] = Task { [weak self] in
            guard let self else { return }
            defer { self.lessonAdmissionTasksByID.removeValue(forKey: taskID) }
            let rootURL = await self.services.resolveProjectRootURL(
                for: sessionID,
                fallbackSessions: fallbackSessions,
                fallbackProject: fallbackProject
            )
            guard let rootURL else { return }
            let updated = await Self.admitProjectLessonOffMainActor(
                candidate: candidate,
                projectRootURL: rootURL,
                store: self.services.projectLessonStore
            )
            guard !Task.isCancelled, let workbench = self.workbench else {
                return
            }
            workbench.orchestration.applyProjectLessonsFromRuntime(updated, for: sessionID)
        }
    }

    @concurrent
    private nonisolated static func admitProjectLessonOffMainActor(
        candidate: ProjectLessonRecord,
        projectRootURL: URL,
        store: ProjectLessonMemoryStore
    ) async -> [ProjectLessonRecord] {
        _ = try? await store.proposeLesson(candidate, projectRootURL: projectRootURL)
        return await store.loadLessons(projectRootURL: projectRootURL)
    }
}

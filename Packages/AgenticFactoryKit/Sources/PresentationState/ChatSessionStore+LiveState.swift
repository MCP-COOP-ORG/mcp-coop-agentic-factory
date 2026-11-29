// ABOUTME: PresentationState/ChatSessionStore+LiveState.swift
// ROLE: Гранулярные проекции активного SessionLiveStateModel и per-session мутаторы потокового состояния, очереди и Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; фоновые мутации изолированы в @ObservationIgnored liveModelsBySessionID.
// CONTEXT: Расширение ChatSessionStore, изолирующее AttributeGraph от фоновых сессий и высокочастотных дельт стриминга.

package import Domain
package import Foundation

extension ChatSessionStore: SessionScopedStore {}

package extension ChatSessionStore {
    static let unboundLiveStateKey = UUID()

    /// Идентификатор активной загруженной или переключённой сессии.
    var activeSessionID: UUID? {
        activeManifest?.sessionID ?? requestedSessionID
    }

    private var effectiveLiveStateSessionID: UUID {
        activeSessionID ?? Self.unboundLiveStateKey
    }

    /// Не-наблюдаемый словарь моделей живого состояния по сессиям (`@ObservationIgnored`), безопасный для чтения
    /// вне активного UI.
    var liveStateBySessionID: [UUID: SessionLiveStateModel] {
        liveModelsBySessionID
    }

    /// Синхронизирует `activeLiveState` с текущей активной сессией без лишних нотификаций Observation.
    func syncActiveLiveState() {
        let model = ensureLiveModel(for: effectiveLiveStateSessionID)
        if activeLiveState !== model {
            activeLiveState = model
        }
    }

    /// Возвращает существующую модель или создаёт новую в `@ObservationIgnored`-словаре.
    func ensureLiveModel(for sessionID: UUID) -> SessionLiveStateModel {
        if let existing = liveModelsBySessionID[sessionID] {
            return existing
        }
        let created = SessionLiveStateModel()
        liveModelsBySessionID[sessionID] = created
        return created
    }

    /// Выполняет точечную мутацию per-session `SessionLiveStateModel` без полного `Equatable`-сравнения и без
    /// инвалидации неактивных/активных графов других сессий.
    func mutateLiveState(for sessionID: UUID?, _ body: (SessionLiveStateModel) -> Void) {
        let targetSessionID = sessionID ?? effectiveLiveStateSessionID
        let model = ensureLiveModel(for: targetSessionID)
        if targetSessionID == effectiveLiveStateSessionID, activeLiveState !== model {
            activeLiveState = model
        }
        let wasRunning = model.isTurnInFlight
        body(model)
        if model.isTurnInFlight != wasRunning {
            onRunningSessionsChanged?(runningSessionIDs)
        }
    }

    /// Удаляет накопленное живое состояние закрытой или удалённой сессии и отменяет её отложенные задачи.
    func evictSession(_ sessionID: UUID) {
        stickyDismissTaskBySessionID.removeValue(forKey: sessionID)?.task.cancel()
        let wasRunning = liveModelsBySessionID[sessionID]?.isTurnInFlight == true
        liveModelsBySessionID.removeValue(forKey: sessionID)
        if wasRunning {
            onRunningSessionsChanged?(runningSessionIDs)
        }
        if activeSessionID == sessionID {
            syncActiveLiveState()
        }
    }

    /// Синхронно переводит стор на целевую сессию до старта асинхронной загрузки таймлайна.
    func prepareForSessionSwitch(_ sessionID: UUID?) {
        guard let sessionID else {
            clearActiveSession()
            return
        }
        guard activeManifest?.sessionID != sessionID || requestedSessionID != sessionID else {
            return
        }
        activeManifest = nil
        messages = []
        events = []
        knownEventIDs.removeAll()
        activeStickyMode = nil
        pendingGrillPayload = nil
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        resetTimelineUIState()
        requestedSessionID = sessionID
        isHydratingTimeline = true
        pendingHydrationEvents.removeAll()
        pendingHydrationEventIDs.removeAll()
        syncActiveLiveState()
    }

    internal func replayPendingHydrationEvents(for sessionID: UUID?) {
        guard !pendingHydrationEvents.isEmpty else { return }
        let bufferedEvents = pendingHydrationEvents
        pendingHydrationEvents.removeAll()
        pendingHydrationEventIDs.removeAll()
        guard let sessionID else { return }
        for bufferedEvent in bufferedEvents where bufferedEvent.sessionID == sessionID {
            applySessionEvent(bufferedEvent)
        }
    }

    internal func acceptsIncomingEvent(_ event: AgentSessionEvent) -> Bool {
        if isHydratingTimeline {
            if event.sessionID == requestedSessionID,
               pendingHydrationEventIDs.insert(event.id).inserted {
                pendingHydrationEvents.append(event)
            }
            return false
        }
        let currentTargetID = activeManifest?.sessionID ?? requestedSessionID
        if let currentTargetID, event.sessionID != currentTargetID {
            return false
        }
        return !knownEventIDs.contains(event.id)
    }

    // MARK: - Гранулярные проекции на активную сессию

    var isTurnInFlight: Bool {
        get { activeLiveState.isTurnInFlight }
        set { mutateLiveState(for: activeSessionID) { $0.isTurnInFlight = newValue } }
    }

    var turnStartedAt: Date? {
        get { activeLiveState.turnStartedAt }
        set { mutateLiveState(for: activeSessionID) { $0.turnStartedAt = newValue } }
    }

    var streamingAssistantText: String {
        activeLiveState.streamingAssistantText
    }

    var streamingReasoningText: String {
        activeLiveState.streamingReasoningText
    }

    var activeModuleSlot: AgentModelModuleKind? {
        activeLiveState.activeModuleSlot
    }

    var liveStreamingSteps: [ConversationAgentStepItem] {
        get { activeLiveState.liveStreamingSteps }
        set { mutateLiveState(for: activeSessionID) { $0.liveStreamingSteps = newValue } }
    }

    var liveTimelineEntries: [ChatLiveTimelineEntry] {
        activeLiveState.liveTimelineEntries
    }

    /// Множество идентификаторов чат-сессий, в которых прямо сейчас выполняется ход агента.
    var runningSessionIDs: Set<UUID> {
        Set(
            liveModelsBySessionID.compactMap { sessionID, state in
                guard sessionID != Self.unboundLiveStateKey, state.isTurnInFlight else { return nil }
                return sessionID
            }
        )
    }

    var liveActorActivities: [ChatLiveActorActivity] {
        get { activeLiveState.liveActorActivities }
        set { mutateLiveState(for: activeSessionID) { $0.liveActorActivities = newValue } }
    }

    var pendingUndoConfirmation: ConversationUndoConfirmationState? {
        get { activeLiveState.pendingUndoConfirmation }
        set { mutateLiveState(for: activeSessionID) { $0.pendingUndoConfirmation = newValue } }
    }

    var pendingLearnProposal: HarnessLearnProposal? {
        get { activeLiveState.pendingLearnProposal }
        set { mutateLiveState(for: activeSessionID) { $0.pendingLearnProposal = newValue } }
    }

    var activeSandboxContourBadge: ActiveSandboxContourBadge {
        activeLiveState.activeSandboxContourBadge
    }

    var blockedSecurityEventsCount: Int {
        activeLiveState.blockedSecurityEventsCount
    }

    var queuedPrompts: [QueuedPromptItem] {
        activeLiveState.queuedPrompts
    }

    var isQueuePaused: Bool {
        activeLiveState.isQueuePaused
    }

    var activeUserMessageID: UUID? {
        activeLiveState.activeUserMessageID
    }

    var thinkingActorsByCode: [String: ChatActorThinkingState] {
        activeLiveState.thinkingActorsByCode
    }

    var thinkingActors: [ChatActorThinkingState] {
        activeLiveState.thinkingActorsByCode.values.sorted { lhs, rhs in
            if lhs.startedAt != rhs.startedAt {
                return lhs.startedAt < rhs.startedAt
            }
            return lhs.actorTag.code < rhs.actorTag.code
        }
    }

    var streamingActorTag: AgentActorTag? {
        activeLiveState.streamingActorTag
    }

    /// Активные потоковые ответы агентов (`[MA]`, `[SA-1..N]`), вычисляемые из `liveTimelineEntries`.
    var streamingResponses: [ChatActorStreamingState] {
        activeLiveState.streamingResponses
    }

    // MARK: - Явные per-session мутаторы потокового состояния, Thinking и бейджей

    func setPendingLearnProposal(_ proposal: HarnessLearnProposal?, sessionID: UUID) {
        mutateLiveState(for: sessionID) { $0.pendingLearnProposal = proposal }
    }

    func appendStreamingChunk(
        _ chunk: String,
        isReasoning: Bool = false,
        actorTag: AgentActorTag = .mainAgent,
        sessionID: UUID? = nil
    ) {
        guard !chunk.isEmpty else { return }
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if !state.isTurnInFlight {
                state.turnStartedAt = Date()
                state.isTurnInFlight = true
            }
            if isReasoning {
                state.streamingReasoningText.append(chunk)
                var thinking = state.thinkingActorsByCode[actorTag.code] ?? ChatActorThinkingState(actorTag: actorTag)
                thinking.reasoningText.append(chunk)
                state.thinkingActorsByCode[actorTag.code] = thinking
            } else {
                let hadText = state.appendChronologicalTextChunk(chunk, for: actorTag)
                if hadText {
                    if state.thinkingActorsByCode[actorTag.code] != nil {
                        state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
                    }
                    if state.liveActorActivities.contains(where: { $0.actorCode == actorTag.code }) {
                        state.liveActorActivities.removeAll { $0.actorCode == actorTag.code }
                    }
                }
            }
        }
    }

    /// Сбрасывает незавершённый потоковый буфер конкретного актора при ретрае/фолбэке модели, возвращая его в
    /// `Thinking`.
    func resetActorPartialStreaming(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            state.removeTrailingTextEntry(for: actorTag)
            if state.isTurnInFlight {
                state.thinkingActorsByCode[actorTag.code] = ChatActorThinkingState(
                    actorTag: actorTag,
                    moduleSlot: .thinking
                )
            }
        }
    }

    /// Завершает потоковую фазу субагента после публикации его сообщения, оставляя активными `[MA]` и других
    /// субагентов.
    func clearSubagentStreamingAndSteps(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if state.thinkingActorsByCode[actorTag.code] != nil {
                state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
            }
            if state.liveActorActivities.contains(where: { $0.actorCode == actorTag.code }) {
                state.liveActorActivities.removeAll { $0.actorCode == actorTag.code }
            }
            if state.liveStreamingSteps.contains(where: { $0.actorTag == actorTag && $0.status != .running }) {
                state.liveStreamingSteps.removeAll { $0.actorTag == actorTag && $0.status != .running }
            }
            state.pruneCompletedEntries(for: actorTag)
        }
    }

    /// Переводит актора в фазу `Thinking`, только если у него нет выполняющегося шага и активного текстового хвоста
    /// (SSOT автомата внутри стора).
    func transitionActorToThinkingIfIdle(
        actorTag: AgentActorTag,
        moduleSlot: AgentModelModuleKind = .thinking,
        requireTurnInFlight: Bool = false,
        sessionID: UUID? = nil
    ) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if requireTurnInFlight, !state.isTurnInFlight {
                return
            }
            let hasRunningStep = state.liveStreamingSteps.contains {
                $0.actorTag == actorTag && $0.status == .running
            }
            let hasTrailingTextStream: Bool = {
                guard let lastEntry = state.liveTimelineEntries.last(where: { $0.actorTag == actorTag }),
                      case let .text(_, _, _, text) = lastEntry else {
                    return false
                }
                return text.trimmedNonEmpty != nil
            }()
            guard !hasRunningStep, !hasTrailingTextStream else { return }
            var entry = state.thinkingActorsByCode[actorTag.code] ?? ChatActorThinkingState(
                actorTag: actorTag,
                moduleSlot: moduleSlot
            )
            entry.moduleSlot = moduleSlot
            if state.thinkingActorsByCode[actorTag.code] != entry {
                state.thinkingActorsByCode[actorTag.code] = entry
            }
        }
    }

    func setActiveModuleSlot(_ slot: AgentModelModuleKind?, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if state.activeModuleSlot != slot {
                state.activeModuleSlot = slot
            }
        }
    }

    /// Фиксирует фазу ожидания ответа LLM (`Thinking`) для конкретного актора в указанной сессии.
    func setActorThinking(
        actorTag: AgentActorTag,
        moduleSlot: AgentModelModuleKind = .thinking,
        reasoningChunk: String? = nil,
        statusDetail: String? = nil,
        isWarning: Bool = false,
        sessionID: UUID? = nil
    ) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            var entry = state.thinkingActorsByCode[actorTag.code] ?? ChatActorThinkingState(
                actorTag: actorTag,
                moduleSlot: moduleSlot
            )
            entry.moduleSlot = moduleSlot
            entry.statusDetail = statusDetail
            entry.isWarning = isWarning
            if let reasoningChunk, !reasoningChunk.isEmpty {
                entry.reasoningText.append(reasoningChunk)
            }
            if state.thinkingActorsByCode[actorTag.code] != entry {
                state.thinkingActorsByCode[actorTag.code] = entry
            }
        }
    }

    /// Снимает фазу ожидания LLM (`Thinking`) для конкретного актора в указанной сессии.
    func clearActorThinking(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if state.thinkingActorsByCode[actorTag.code] != nil {
                state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
            }
        }
    }

    func updateSandboxContourBadge(_ badge: ActiveSandboxContourBadge, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if state.activeSandboxContourBadge != badge {
                state.activeSandboxContourBadge = badge
            }
            if state.blockedSecurityEventsCount != badge.blockedThreatsCount {
                state.blockedSecurityEventsCount = badge.blockedThreatsCount
            }
        }
    }

    func updateActiveSandboxTier(
        _ tier: SandboxTier,
        isShadowDryRunActive: Bool = false,
        sessionID: UUID? = nil
    ) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            let nextBadge = ActiveSandboxContourBadge(
                tier: tier,
                isShadowDryRunActive: isShadowDryRunActive,
                blockedThreatsCount: state.blockedSecurityEventsCount,
                latestEventKind: state.activeSandboxContourBadge.latestEventKind
            )
            if state.activeSandboxContourBadge != nextBadge {
                state.activeSandboxContourBadge = nextBadge
            }
        }
    }

    func recordBlockedSecurityEvent(kind: SecurityAuditEventKind? = nil, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            state.blockedSecurityEventsCount += 1
            state.activeSandboxContourBadge = ActiveSandboxContourBadge(
                tier: state.activeSandboxContourBadge.tier,
                isShadowDryRunActive: state.activeSandboxContourBadge.isShadowDryRunActive,
                blockedThreatsCount: state.blockedSecurityEventsCount,
                latestEventKind: kind ?? state.activeSandboxContourBadge.latestEventKind
            )
        }
    }

    func resetStreamingState(for sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { $0.resetStreaming() }
    }
}

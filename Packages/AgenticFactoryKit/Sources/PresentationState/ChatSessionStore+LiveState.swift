// ABOUTME: PresentationState/ChatSessionStore+LiveState.swift
// ROLE: Вычисляемые проекции активного ChatSessionLiveState и per-session мутаторы потокового состояния, очереди и Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; мутации изолированы в liveStateBySessionID[sessionID].
// CONTEXT: Расширение ChatSessionStore, обеспечивающее обратную совместимость View-геттеров и строгую изоляцию по sessionID.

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

    private var activeLiveState: ChatSessionLiveState {
        liveStateBySessionID[effectiveLiveStateSessionID] ?? .idle
    }

    /// Выполняет мутацию per-session живого состояния для указанной сессии.
    func mutateLiveState(for sessionID: UUID?, _ body: (inout ChatSessionLiveState) -> Void) {
        let targetSessionID = sessionID ?? effectiveLiveStateSessionID
        let current = liveStateBySessionID[targetSessionID] ?? .idle
        var updated = current
        body(&updated)
        guard updated != current else { return }
        liveStateBySessionID[targetSessionID] = updated
        if updated.isTurnInFlight != current.isTurnInFlight {
            onRunningSessionsChanged?(runningSessionIDs)
        }
    }

    /// Удаляет накопленное живое состояние закрытой или удалённой сессии.
    func evictSession(_ sessionID: UUID) {
        let wasRunning = liveStateBySessionID[sessionID]?.isTurnInFlight == true
        liveStateBySessionID.removeValue(forKey: sessionID)
        if wasRunning {
            onRunningSessionsChanged?(runningSessionIDs)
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
        activeStickyMode = nil
        pendingGrillPayload = nil
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        resetTimelineUIState()
        requestedSessionID = sessionID
        isHydratingTimeline = true
        pendingHydrationEvents.removeAll()
    }

    internal func replayPendingHydrationEvents(for sessionID: UUID?) {
        guard !pendingHydrationEvents.isEmpty else { return }
        let bufferedEvents = pendingHydrationEvents
        pendingHydrationEvents.removeAll()
        guard let sessionID else { return }
        for bufferedEvent in bufferedEvents where bufferedEvent.sessionID == sessionID {
            applySessionEvent(bufferedEvent)
        }
    }

    internal func acceptsIncomingEvent(_ event: AgentSessionEvent) -> Bool {
        if isHydratingTimeline {
            if event.sessionID == requestedSessionID,
               !pendingHydrationEvents.contains(where: { $0.id == event.id }) {
                pendingHydrationEvents.append(event)
            }
            return false
        }
        let currentTargetID = activeManifest?.sessionID ?? requestedSessionID
        if let currentTargetID, event.sessionID != currentTargetID {
            return false
        }
        return !events.contains(where: { $0.id == event.id })
    }

    // MARK: - Проекции на активную сессию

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
            liveStateBySessionID.compactMap { sessionID, state in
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
            }
            state.isTurnInFlight = true
            if isReasoning {
                state.streamingReasoningText.append(chunk)
                var thinking = state.thinkingActorsByCode[actorTag.code] ?? ChatActorThinkingState(actorTag: actorTag)
                thinking.reasoningText.append(chunk)
                state.thinkingActorsByCode[actorTag.code] = thinking
            } else {
                appendAssistantChunk(chunk, for: actorTag, into: &state)
            }
        }
    }

    private func appendAssistantChunk(
        _ chunk: String,
        for actorTag: AgentActorTag,
        into state: inout ChatSessionLiveState
    ) {
        let hadText = appendChronologicalTextChunk(chunk, for: actorTag, into: &state.liveTimelineEntries)
        if hadText {
            state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
            state.liveActorActivities.removeAll { $0.actorCode == actorTag.code }
        }
    }

    @discardableResult
    private func appendChronologicalTextChunk(
        _ chunk: String,
        for actorTag: AgentActorTag,
        into entries: inout [ChatLiveTimelineEntry]
    ) -> Bool {
        if case let .text(id, lastActor, roleTitle, existing) = entries.last, lastActor == actorTag {
            var updated = existing + chunk
            if existing.trimmedNonEmpty == nil, updated.trimmedNonEmpty != nil {
                updated = String(updated.drop(while: \.isWhitespace))
            }
            entries[entries.count - 1] = .text(id: id, actorTag: actorTag, actorRoleTitle: roleTitle, text: updated)
            return updated.trimmedNonEmpty != nil
        }
        let cleaned = String(chunk.drop(while: \.isWhitespace))
        guard cleaned.trimmedNonEmpty != nil else { return false }
        entries.append(.text(
            id: UUID(),
            actorTag: actorTag,
            actorRoleTitle: actorTag.defaultRoleTitle,
            text: cleaned
        ))
        return true
    }

    /// Сбрасывает незавершённый потоковый буфер конкретного актора при ретрае/фолбэке модели, возвращая его в
    /// `Thinking`.
    func resetActorPartialStreaming(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if let lastIndex = state.liveTimelineEntries.lastIndex(where: { $0.actorTag == actorTag }),
               case .text = state.liveTimelineEntries[lastIndex] {
                state.liveTimelineEntries.remove(at: lastIndex)
            }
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
            state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
            state.liveActorActivities.removeAll { $0.actorCode == actorTag.code }
            state.liveStreamingSteps.removeAll { $0.actorTag == actorTag && $0.status != .running }
            state.liveTimelineEntries = state.liveTimelineEntries.compactMap { entry in
                guard entry.actorTag == actorTag else { return entry }
                switch entry {
                case .text:
                    return nil
                case let .steps(id, actor, items):
                    let running = items.filter { $0.status == .running }
                    return running.isEmpty ? nil : .steps(id: id, actorTag: actor, items: running)
                }
            }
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
            state.thinkingActorsByCode[actorTag.code] = entry
        }
    }

    func setActiveModuleSlot(_ slot: AgentModelModuleKind?, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { $0.activeModuleSlot = slot }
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
            state.thinkingActorsByCode[actorTag.code] = entry
        }
    }

    /// Снимает фазу ожидания LLM (`Thinking`) для конкретного актора в указанной сессии.
    func clearActorThinking(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
        }
    }

    func updateSandboxContourBadge(_ badge: ActiveSandboxContourBadge, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            state.activeSandboxContourBadge = badge
            state.blockedSecurityEventsCount = badge.blockedThreatsCount
        }
    }

    func updateActiveSandboxTier(
        _ tier: SandboxTier,
        isShadowDryRunActive: Bool = false,
        sessionID: UUID? = nil
    ) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            state.activeSandboxContourBadge = ActiveSandboxContourBadge(
                tier: tier,
                isShadowDryRunActive: isShadowDryRunActive,
                blockedThreatsCount: state.blockedSecurityEventsCount,
                latestEventKind: state.activeSandboxContourBadge.latestEventKind
            )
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

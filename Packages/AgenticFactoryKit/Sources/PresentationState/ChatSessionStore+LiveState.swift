// ABOUTME: PresentationState/ChatSessionStore+LiveState.swift
// ROLE: Вычисляемые проекции активного ChatSessionLiveState и per-session мутаторы потокового состояния, очереди и Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; мутации изолированы в liveStateBySessionID[sessionID].
// CONTEXT: Расширение ChatSessionStore, обеспечивающее обратную совместимость View-геттеров и строгую изоляцию по sessionID.

package import Domain
package import Foundation

package extension ChatSessionStore {
    static let unboundLiveStateKey = UUID()

    /// Идентификатор активной загруженной сессии.
    var activeSessionID: UUID? {
        activeManifest?.sessionID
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
    }

    /// Удаляет накопленное живое состояние закрытой или удалённой сессии.
    func evictSession(_ sessionID: UUID) {
        liveStateBySessionID.removeValue(forKey: sessionID)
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

    /// Активные потоковые ответы агентов (`[MA]`, `[SA-1..N]`), отсортированные по моменту начала вывода.
    var streamingResponses: [ChatActorStreamingState] {
        activeLiveState.streamingResponsesByActorCode.values
            .filter { $0.text.trimmedNonEmpty != nil }
            .sorted { lhs, rhs in
                if lhs.startedAt != rhs.startedAt {
                    return lhs.startedAt < rhs.startedAt
                }
                return lhs.actorTag.code < rhs.actorTag.code
            }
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
        var entry = state.streamingResponsesByActorCode[actorTag.code] ?? ChatActorStreamingState(
            actorTag: actorTag,
            actorRoleTitle: actorTag.defaultRoleTitle
        )
        let hadNonEmptyBefore = entry.text.trimmedNonEmpty != nil
        entry.text.append(chunk)
        if !hadNonEmptyBefore, entry.text.trimmedNonEmpty != nil {
            entry.text = String(entry.text.drop(while: \.isWhitespace))
        }
        state.streamingResponsesByActorCode[actorTag.code] = entry

        if entry.text.trimmedNonEmpty != nil {
            state.streamingActorTag = actorTag
            state.streamingAssistantText = entry.text
            state.thinkingActorsByCode.removeValue(forKey: actorTag.code)
            state.liveActorActivities.removeAll { $0.actorCode == actorTag.code }
        } else if state.streamingActorTag == nil {
            state.streamingAssistantText.append(chunk)
        }
    }

    /// Сбрасывает незавершённый потоковый буфер конкретного актора при ретрае/фолбэке модели, возвращая его в
    /// `Thinking`.
    func resetActorPartialStreaming(for actorTag: AgentActorTag, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            clearActorStreamingBuffer(for: actorTag, in: &state)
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
            clearActorStreamingBuffer(for: actorTag, in: &state)
        }
    }

    private func clearActorStreamingBuffer(for actorTag: AgentActorTag, in state: inout ChatSessionLiveState) {
        state.streamingResponsesByActorCode.removeValue(forKey: actorTag.code)
        if state.streamingActorTag == actorTag {
            if let fallback = state.streamingResponsesByActorCode.values
                .filter({ $0.text.trimmedNonEmpty != nil })
                .sorted(by: { $0.startedAt < $1.startedAt })
                .last {
                state.streamingActorTag = fallback.actorTag
                state.streamingAssistantText = fallback.text
            } else {
                state.streamingActorTag = nil
                state.streamingAssistantText = ""
            }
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

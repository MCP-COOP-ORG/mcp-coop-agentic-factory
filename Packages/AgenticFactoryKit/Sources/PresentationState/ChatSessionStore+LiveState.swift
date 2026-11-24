// ABOUTME: PresentationState/ChatSessionStore+LiveState.swift
// ROLE: Вычисляемые проекции активного ChatSessionLiveState и per-session мутаторы потокового состояния.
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

    // MARK: - Проекции на активную сессию (совместимость с FeatureChat)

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

    var lastErrorMessage: String? {
        get { activeLiveState.lastErrorMessage }
        set { mutateLiveState(for: activeSessionID) { $0.lastErrorMessage = newValue } }
    }

    var activeSandboxContourBadge: ActiveSandboxContourBadge {
        activeLiveState.activeSandboxContourBadge
    }

    var blockedSecurityEventsCount: Int {
        activeLiveState.blockedSecurityEventsCount
    }

    // MARK: - Явные per-session мутаторы потокового состояния и бейджей

    func setPendingLearnProposal(_ proposal: HarnessLearnProposal?, sessionID: UUID) {
        mutateLiveState(for: sessionID) { $0.pendingLearnProposal = proposal }
    }

    func appendStreamingChunk(_ chunk: String, isReasoning: Bool = false, sessionID: UUID? = nil) {
        guard !chunk.isEmpty else { return }
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { state in
            if !state.isTurnInFlight {
                state.turnStartedAt = Date()
            }
            state.isTurnInFlight = true
            if isReasoning {
                state.streamingReasoningText.append(chunk)
            } else {
                state.streamingAssistantText.append(chunk)
            }
        }
    }

    func setActiveModuleSlot(_ slot: AgentModelModuleKind?, sessionID: UUID? = nil) {
        let targetSessionID = sessionID ?? activeSessionID
        mutateLiveState(for: targetSessionID) { $0.activeModuleSlot = slot }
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

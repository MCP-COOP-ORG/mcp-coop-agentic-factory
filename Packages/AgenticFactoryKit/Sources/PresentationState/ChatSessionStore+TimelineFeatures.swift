// ABOUTME: PresentationState/ChatSessionStore+TimelineFeatures.swift
// ROLE: Координация живых шагов операций, якорной навигации, нижнего оверлея интерактивов и отката с возвратом черновика.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; побочные эффекты выполняются только через ChatSessionActionPort.
// CONTEXT: Расширение ChatSessionStore для поддержки групповой интерактивной ленты чата.

package import Domain
package import Foundation

/// Целевой якорь автоматического доскролла ленты чата к самой актуальной позиции.
package enum ChatTimelineScrollAnchor: Equatable, Sendable {
    case streamingTurn
    case message(UUID)
}

/// Активный тип нижнего плавающего интерактивного оверлея чата.
package enum ChatInteractiveOverlayKind: Equatable {
    case grill(InteractiveGrillQuestionPayload)
    case learn(HarnessLearnProposal)
    case planProceed(messageID: UUID)
}

package extension ChatSessionStore {
    /// Целевой якорь для автоматической прокрутки чата вниз при открытии вкладки и стриминге.
    var latestAutoScrollAnchor: ChatTimelineScrollAnchor? {
        if isTurnInFlight {
            return .streamingTurn
        }
        return messages.last.map { .message($0.id) }
    }

    /// Название текущего выполняемого потокового шага для индикатора прогресса ожидания.
    var activeLiveStepTitle: String? {
        liveStreamingSteps.last(where: { $0.status == .running }).map { $0.targetLabel ?? $0.title }
    }
    /// Приоритетный активный интерактив для нижнего плавающего оверлея (`AC-7`).
    var activeInteractiveOverlay: ChatInteractiveOverlayKind? {
        if let pendingGrillPayload {
            return .grill(pendingGrillPayload)
        }
        if let pendingLearnProposal {
            return .learn(pendingLearnProposal)
        }
        if let pendingPlanConfirmationMessageID {
            return .planProceed(messageID: pendingPlanConfirmationMessageID)
        }
        return nil
    }

    // MARK: - Живой поток операций и раскрытие шагов (AC-5)

    /// Добавляет или обновляет шаг в списке активных потоковых операций.
    func upsertLiveStreamingStep(_ step: ConversationAgentStepItem) {
        if let index = liveStreamingSteps.firstIndex(where: { $0.id == step.id }) {
            liveStreamingSteps[index] = step
        } else {
            liveStreamingSteps.append(step)
        }
    }

    /// Переключает состояние раскрытия свёрнутой группы операций для сообщения.
    func toggleStepGroupExpansion(for messageID: UUID) {
        expandedStepGroupMessageIDs.toggle(messageID)
    }

    /// Переключает состояние раскрытия детального вывода конкретной операции.
    func toggleStepDetailExpansion(for stepID: UUID) {
        expandedStepIDs.toggle(stepID)
    }

    // MARK: - Координация якорной навигации (AC-8)

    /// Обновляет активный видимый пользователем промпт при прокрутке ленты.
    func updateActiveVisibleUserMessage(_ messageID: UUID?) {
        guard activeVisibleUserMessageID != messageID else { return }
        activeVisibleUserMessageID = messageID
    }

    /// Запрашивает плавную прокрутку ленты к указанному пользовательскому промпту.
    func requestScrollToUserMessage(_ messageID: UUID) {
        scrollRequestTargetID = messageID
        scrollRequestNonce &+= 1
    }

    // MARK: - Управление нижним оверлеем интерактивов (AC-7)

    /// Сворачивает или разворачивает нижний плавающий оверлей.
    func setInteractiveOverlayMinimized(_ minimized: Bool) {
        isInteractiveOverlayMinimized = minimized
    }

    /// Отклоняет активное предложение `/learn` с закрытием оверлея и фиксацией компактного итога в ленте.
    func dismissLearnProposal() {
        let dismissed = pendingLearnProposal
        pendingLearnProposal = nil
        isInteractiveOverlayMinimized = false
        guard let dismissed else { return }
        let targetMessageID = messages.last(where: { $0.role == .agent })?.id
        Task {
            await recordInteractiveOutcome(
                .learnDecision(kind: dismissed.kind, slug: dismissed.suggestedSlug, accepted: false),
                for: targetMessageID
            )
        }
    }

    /// Снимает запрос подтверждения перехода к выполнению `/plan`.
    func dismissPlanConfirmation() {
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
    }

    /// Подтверждает переход к выполнению плана, фиксирует компактный итог `.planConfirmed` и отправляет ход.
    func confirmPlanProceed(prompt: String) async {
        let targetID = pendingPlanConfirmationMessageID ?? messages.last(where: { $0.role == .agent })?.id
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        await recordInteractiveOutcome(.planConfirmed, for: targetID)
        await submitTurn(PromptTurnSubmission(prompt: prompt))
    }

    /// Оптимистично и персистентно записывает компактный итог интерактива в сообщение агента.
    func recordInteractiveOutcome(_ outcome: ConversationInteractiveOutcome, for messageID: UUID?) async {
        guard let messageID,
              let index = messages.firstIndex(where: { $0.id == messageID && $0.role == .agent }) else {
            return
        }
        messages[index].interactiveOutcome = outcome
        guard let sessionID = activeManifest?.sessionID else { return }
        let actorTag = messages[index].actorTag
        try? await port.recordInteractiveOutcome(sessionID, messageID, actorTag, outcome)
    }

    // MARK: - Платформенные действия и откат с возвратом черновика (AC-4, AC-5)

    /// Выполняет откат к пользовательскому промпту и при успехе возвращает его черновик в композер.
    @discardableResult
    func confirmUndo(for messageID: UUID, revertFileChanges: Bool) async -> Bool {
        guard let index = messages.firstIndex(where: { $0.id == messageID && $0.role == .user }) else {
            return false
        }
        let targetMessage = messages[index]
        let hasChangesOnward = messages[index...].contains { $0.hasFileChangesInTurn }
        let confirmation = ConversationUndoConfirmationState(
            messageID: targetMessage.id,
            promptText: targetMessage.text,
            attachments: targetMessage.attachments,
            mentions: targetMessage.mentions,
            hasFileChangesFromTurnOnward: hasChangesOnward,
            revertFileChanges: revertFileChanges
        )
        let succeeded = await rollbackToUserPrompt(
            userEventID: messageID,
            revertFileChanges: revertFileChanges
        )
        guard succeeded else { return false }
        port.restoreDraftAfterUndo(confirmation)
        return true
    }

    /// Открывает указанный файл в Finder через платформенный порт.
    func revealFileInFinder(_ filePath: String) {
        port.revealInFinder(filePath)
    }

    /// Открывает встроенный Live Browser через платформенный порт.
    func openLiveBrowser() {
        port.openLiveBrowser()
    }

    /// Фиксирует или снимает (повторным кликом) оценку качества выполнения задачи агентом и сохраняет её в журнал сессии.
    func rateAgentTurn(messageID: UUID, rating: AgentTurnTaskRating) async {
        guard let index = messages.firstIndex(where: { $0.id == messageID && $0.role == .agent }) else {
            return
        }
        let previousRating = messages[index].taskRating
        let resolvedRating: AgentTurnTaskRating? = (previousRating == rating) ? nil : rating
        let actorTag = messages[index].actorTag
        messages[index].taskRating = resolvedRating

        guard let sessionID = activeManifest?.sessionID else { return }
        do {
            try await port.rateAgentTurn(sessionID, messageID, actorTag, resolvedRating)
        } catch {
            messages[index].taskRating = previousRating
            lastErrorMessage = formatError(error)
        }
    }
}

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

/// Живая строка активности конкретного актора (`[MA]`, `[SA-1]`, `[SA-4]`) во время выполнения хода.
package struct ChatLiveActorActivity: Identifiable, Equatable, Sendable {
    package let actorCode: String
    package let statusText: String
    package let isWarning: Bool

    package var id: String {
        actorCode
    }

    package init(actorCode: String, statusText: String, isWarning: Bool = false) {
        self.actorCode = actorCode
        self.statusText = statusText
        self.isWarning = isWarning
    }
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

    /// Обновляет или добавляет живую строку активности актора (`[MA]`, `[SA-1]`, `[SA-4]`) в индикаторе прогресса чата.
    func upsertLiveActorActivity(
        actorCode: String,
        statusText: String,
        isWarning: Bool = false,
        sessionID: UUID? = nil
    ) {
        let cleanText = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !actorCode.isEmpty, !cleanText.isEmpty else { return }
        let entry = ChatLiveActorActivity(actorCode: actorCode, statusText: cleanText, isWarning: isWarning)
        mutateLiveState(for: sessionID ?? activeSessionID) { state in
            if let index = state.liveActorActivities.firstIndex(where: { $0.actorCode == actorCode }) {
                state.liveActorActivities[index] = entry
            } else {
                state.liveActorActivities.append(entry)
                let maxVisibleActors = 6
                if state.liveActorActivities.count > maxVisibleActors {
                    state.liveActorActivities.removeFirst(state.liveActorActivities.count - maxVisibleActors)
                }
            }
        }
    }

    /// Удаляет строку активности актора после его выхода из рабочего состояния.
    func removeLiveActorActivity(actorCode: String, sessionID: UUID? = nil) {
        mutateLiveState(for: sessionID ?? activeSessionID) { state in
            state.liveActorActivities.removeAll { $0.actorCode == actorCode }
        }
    }

    /// Применяет доменное событие шины к живому индикатору «кто и что делает» во время активного хода.
    func applyLiveActivitySignal(from event: AgentSessionEvent) {
        let targetSessionID = activeSessionID == nil ? Self.unboundLiveStateKey : event.sessionID
        guard liveStateBySessionID[targetSessionID]?.isTurnInFlight == true else { return }
        switch event.payload {
        case let .subagentSpawned(contextSlice):
            upsertLiveActorActivity(
                actorCode: contextSlice.agentID.code,
                statusText: contextSlice.taskGoal,
                isWarning: false,
                sessionID: targetSessionID
            )
        case let .subagentStateChanged(state, _):
            if state != .working {
                removeLiveActorActivity(actorCode: event.actorTag.code, sessionID: targetSessionID)
                clearActorThinking(for: event.actorTag, sessionID: targetSessionID)
                clearSubagentStreamingAndSteps(for: event.actorTag, sessionID: targetSessionID)
            }
        case let .logEmitted(record):
            applyLogActivitySignal(record, sessionID: targetSessionID)
        default:
            break
        }
    }

    private func applyLogActivitySignal(_ record: AgentRuntimeLogRecord, sessionID: UUID) {
        let code = record.actorTag.code
        switch record.diagnosticCode {
        case let .llmFallbackTriggered(failedModel, nextModel, _):
            recordThinkingAndActivityStatus(
                actorTag: record.actorTag, summary: "\(failedModel) → \(nextModel)",
                isWarning: true, sessionID: sessionID
            )
        case let .llmRateLimitCooldownRetry(modelTitle, waitSeconds, attempt, maxAttempts):
            recordThinkingAndActivityStatus(
                actorTag: record.actorTag, summary: "\(modelTitle) · \(attempt)/\(maxAttempts) (\(waitSeconds)s)",
                isWarning: true, sessionID: sessionID
            )
        case let .llmRateLimitPacingWait(modelTitle, seconds):
            recordThinkingAndActivityStatus(
                actorTag: record.actorTag, summary: "\(modelTitle) · \(seconds)s",
                isWarning: false, sessionID: sessionID
            )
        case let .llmRateLimitChainRotated(throttledModel, readyModel):
            recordThinkingAndActivityStatus(
                actorTag: record.actorTag, summary: "\(throttledModel) → \(readyModel)",
                isWarning: true, sessionID: sessionID
            )
        case let .llmDailyQuotaExhausted(modelTitle, limit):
            recordThinkingAndActivityStatus(
                actorTag: record.actorTag, summary: "\(modelTitle) · \(limit) RPD",
                isWarning: true, sessionID: sessionID
            )
        case let .llmRequestFailed(modelTitle, reason):
            upsertLiveActorActivity(
                actorCode: code,
                statusText: "\(modelTitle): \(reason)",
                isWarning: true,
                sessionID: sessionID
            )
        case .toolFailed:
            upsertLiveActorActivity(actorCode: code, statusText: record.message, isWarning: true, sessionID: sessionID)
        case .toolExecuted:
            upsertLiveActorActivity(actorCode: code, statusText: record.message, isWarning: false, sessionID: sessionID)
        default:
            let invokingPrefix = "[TOOL] Invoking "
            if record.message.hasPrefix(invokingPrefix) {
                let detail = String(record.message.dropFirst(invokingPrefix.count))
                upsertLiveActorActivity(actorCode: code, statusText: detail, isWarning: false, sessionID: sessionID)
            }
        }
    }

    private func recordThinkingAndActivityStatus(
        actorTag: AgentActorTag,
        summary: String,
        isWarning: Bool,
        sessionID: UUID
    ) {
        upsertLiveActorActivity(
            actorCode: actorTag.code,
            statusText: summary,
            isWarning: isWarning,
            sessionID: sessionID
        )
        updateThinkingStatusIfPresent(actorTag: actorTag, detail: summary, isWarning: isWarning, sessionID: sessionID)
    }

    private func updateThinkingStatusIfPresent(
        actorTag: AgentActorTag,
        detail: String,
        isWarning: Bool,
        sessionID: UUID
    ) {
        mutateLiveState(for: sessionID) { state in
            var entry = state.thinkingActorsByCode[actorTag.code] ?? ChatActorThinkingState(actorTag: actorTag)
            entry.statusDetail = detail
            entry.isWarning = isWarning
            state.thinkingActorsByCode[actorTag.code] = entry
        }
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

    /// Добавляет или обновляет шаг в списке активных потоковых операций и в хронологической ленте хода.
    func upsertLiveStreamingStep(_ step: ConversationAgentStepItem, sessionID: UUID? = nil) {
        mutateLiveState(for: sessionID ?? activeSessionID) { state in
            if let index = state.liveStreamingSteps.firstIndex(where: { $0.id == step.id }) {
                state.liveStreamingSteps[index] = step
            } else {
                state.liveStreamingSteps.append(step)
            }
            state.upsertChronologicalStep(step)
        }
    }

    /// Возвращает `true`, если группа операций сообщения раскрыта (по умолчанию все группы раскрыты).
    func isStepGroupExpanded(for messageID: UUID) -> Bool {
        !collapsedStepGroupMessageIDs.contains(messageID)
    }

    /// Переключает состояние сворачивания группы операций для сообщения.
    func toggleStepGroupExpansion(for messageID: UUID) {
        collapsedStepGroupMessageIDs.toggle(messageID)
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

    /// Пересчитывает кэш пользовательских промптов для якорной полосы при изменении `messages`.
    func rebuildAnchorRailPrompts() {
        let nextPrompts: [ChatAnchorRailInput] = messages.compactMap { message in
            guard message.role == .user else { return nil }
            let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = trimmed.isEmpty ? message.firstLinePreview : trimmed
            return ChatAnchorRailInput(id: message.id, preview: preview, timestamp: message.timestamp)
        }
        guard cachedAnchorRailPrompts != nextPrompts else { return }
        cachedAnchorRailPrompts = nextPrompts
        rebuildAnchorRailSegments()
    }

    /// Пересчитывает видимые сегменты якорной полосы при изменении промптов или активного сообщения.
    func rebuildAnchorRailSegments() {
        let nextSegments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: cachedAnchorRailPrompts,
            activeMessageID: activeVisibleUserMessageID
        )
        if anchorRailSegments != nextSegments {
            anchorRailSegments = nextSegments
        }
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

    /// Подтверждает переход к выполнению плана, снимает `/plan`, фиксирует `.planConfirmed` и отправляет ход.
    func confirmPlanProceed(prompt: String) async {
        let targetID = pendingPlanConfirmationMessageID ?? messages.last(where: { $0.role == .agent })?.id
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        if activeStickyMode?.commandKind == .plan {
            activeStickyMode = nil
            if let sessionID = activeManifest?.sessionID {
                await port.dismissStickyMode(sessionID)
            }
        }
        await recordInteractiveOutcome(.planConfirmed, for: targetID)
        await enqueueOrSubmit(PromptTurnSubmission(prompt: prompt))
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

    /// Фиксирует или снимает (повторным кликом) оценку качества выполнения задачи агентом и сохраняет её в журнал
    /// сессии.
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
            if activeManifest?.sessionID == sessionID,
               let currentIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .agent }) {
                messages[currentIndex].taskRating = previousRating
            }
        }
    }
}

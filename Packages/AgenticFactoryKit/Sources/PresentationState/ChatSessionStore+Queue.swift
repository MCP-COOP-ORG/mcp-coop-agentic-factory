// ABOUTME: PresentationState/ChatSessionStore+Queue.swift
// ROLE: Неблокирующая per-session FIFO-очередь промптов, авто-дренирование, пауза при ошибке/отмене, Steer и Retry.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; все операции изолированы по sessionID через ChatSessionActionPort.
// CONTEXT: Расширение ChatSessionStore для конвейерного мессенджера в модуле PresentationState.

package import Domain
package import Foundation

/// Неизменяемый пакет отправки пользовательского хода в `ChatSessionStore`.
package struct PromptTurnSubmission: Equatable {
    package let id: UUID
    package let prompt: String
    package let actorTag: AgentActorTag
    package let resolvedMentions: [AtMentionAttachment]
    package let attachmentURLs: [URL]
    package let invokedSlashCommand: ParsedSlashCommandInvocation?
    package var steeringScope: ContextSteeringScope?
    package let isRaceModeEnabled: Bool

    package init(
        id: UUID = UUID(),
        prompt: String,
        actorTag: AgentActorTag = .defaultRoot,
        resolvedMentions: [AtMentionAttachment] = [],
        attachmentURLs: [URL] = [],
        invokedSlashCommand: ParsedSlashCommandInvocation? = nil,
        steeringScope: ContextSteeringScope? = nil,
        isRaceModeEnabled: Bool = false
    ) {
        self.id = id
        self.prompt = prompt
        self.actorTag = actorTag
        self.resolvedMentions = resolvedMentions
        self.attachmentURLs = attachmentURLs
        self.invokedSlashCommand = invokedSlashCommand
        self.steeringScope = steeringScope
        self.isRaceModeEnabled = isRaceModeEnabled
    }
}

package extension QueuedPromptItem {
    /// Создаёт элемент очереди из готового пакета отправки пользовательского хода.
    init(
        id: UUID = UUID(),
        enqueuedAt: Date = Date(),
        submission: PromptTurnSubmission
    ) {
        self.init(
            id: id,
            enqueuedAt: enqueuedAt,
            prompt: submission.prompt,
            actorTag: submission.actorTag,
            resolvedMentions: submission.resolvedMentions,
            attachmentURLs: submission.attachmentURLs,
            invokedSlashCommand: submission.invokedSlashCommand
        )
    }

    /// Преобразует элемент очереди обратно в пакет отправки хода.
    var submission: PromptTurnSubmission {
        PromptTurnSubmission(
            prompt: prompt,
            actorTag: actorTag,
            resolvedMentions: resolvedMentions,
            attachmentURLs: attachmentURLs,
            invokedSlashCommand: invokedSlashCommand
        )
    }
}

package extension ChatSessionStore {
    /// Синхронно запускает отправку или ставит промпт в очередь на текущем тике `@MainActor` (0 мс задержки).
    func submitOrEnqueue(_ submission: PromptTurnSubmission, for explicitSessionID: UUID? = nil) {
        guard let sessionID = explicitSessionID ?? activeSessionID else { return }
        guard canStartImmediateTurn(for: sessionID) else {
            appendQueuedPrompt(submission, for: sessionID)
            return
        }
        let turnToken = prepareTurnSubmissionState(submission, for: sessionID)
        Task {
            await executePreparedTurn(submission, turnToken: turnToken, for: sessionID)
        }
    }

    /// Отправляет промпт немедленно либо ставит в локальную FIFO-очередь текущей сессии, если ход уже идёт или очередь
    /// на паузе.
    func enqueueOrSubmit(_ submission: PromptTurnSubmission, for explicitSessionID: UUID? = nil) async {
        guard let sessionID = explicitSessionID ?? activeSessionID else { return }
        guard canStartImmediateTurn(for: sessionID) else {
            appendQueuedPrompt(submission, for: sessionID)
            return
        }
        await submitTurn(submission, for: sessionID)
    }

    private func canStartImmediateTurn(for sessionID: UUID) -> Bool {
        guard let state = liveStateBySessionID[sessionID] else { return true }
        let effectivelyPaused = state.isQueuePaused && !state.queuedPrompts.isEmpty
        return !state.isTurnInFlight && !effectivelyPaused
    }

    private func appendQueuedPrompt(_ submission: PromptTurnSubmission, for sessionID: UUID) {
        let item = QueuedPromptItem(submission: submission)
        mutateLiveState(for: sessionID) { liveState in
            liveState.queuedPrompts.append(item)
        }
        userSubmitScrollNonce &+= 1
    }

    /// После успешного завершения хода автоматически запускает следующий элемент FIFO-очереди, если она не на паузе.
    func drainQueueIfPossible(for sessionID: UUID) async {
        guard let state = liveStateBySessionID[sessionID],
              !state.isTurnInFlight,
              !state.isQueuePaused,
              !state.queuedPrompts.isEmpty else {
            return
        }
        var nextItem: QueuedPromptItem?
        mutateLiveState(for: sessionID) { liveState in
            guard !liveState.queuedPrompts.isEmpty else { return }
            nextItem = liveState.queuedPrompts.removeFirst()
        }
        guard let nextItem else { return }
        await submitTurn(nextItem.submission, for: sessionID)
    }

    /// Удаляет ожидающий промпт из очереди активной сессии без следа в истории.
    func removeQueuedPrompt(id: UUID) {
        guard let sessionID = activeSessionID else { return }
        mutateLiveState(for: sessionID) { state in
            state.queuedPrompts.removeAll { $0.id == id }
            if state.queuedPrompts.isEmpty {
                state.isQueuePaused = false
            }
        }
    }

    /// Удаляет промпт из очереди и возвращает его текст, вложения и `@`-упоминания в композер для правки.
    func editQueuedPrompt(id: UUID) {
        guard let sessionID = activeSessionID else { return }
        var removedItem: QueuedPromptItem?
        mutateLiveState(for: sessionID) { state in
            guard let index = state.queuedPrompts.firstIndex(where: { $0.id == id }) else { return }
            removedItem = state.queuedPrompts.remove(at: index)
            if state.queuedPrompts.isEmpty {
                state.isQueuePaused = false
            }
        }
        guard let removedItem else { return }
        port.restoreQueuedDraft(removedItem)
    }

    /// Отменяет текущий активный ход без постановки очереди на паузу и немедленно запускает выбранный промпт («Перебить
    /// сейчас»).
    func interruptAndRunQueuedPrompt(id: UUID) async {
        guard let sessionID = activeSessionID else { return }
        var targetItem: QueuedPromptItem?
        mutateLiveState(for: sessionID) { state in
            guard let index = state.queuedPrompts.firstIndex(where: { $0.id == id }) else { return }
            targetItem = state.queuedPrompts.remove(at: index)
            state.isQueuePaused = false
        }
        guard let targetItem else { return }
        if liveStateBySessionID[sessionID]?.isTurnInFlight == true {
            await cancelActiveTurn(for: sessionID, pauseQueueIfNonEmpty: false)
        }
        await submitTurn(targetItem.submission, for: sessionID)
    }

    /// Снимает паузу очереди и немедленно запускает следующий ожидающий промпт.
    func resumePausedQueue() async {
        guard let sessionID = activeSessionID else { return }
        mutateLiveState(for: sessionID) { $0.isQueuePaused = false }
        await drainQueueIfPossible(for: sessionID)
    }

    /// Очищает все ожидающие промпты и сбрасывает состояние паузы очереди.
    func clearPausedQueue() {
        guard let sessionID = activeSessionID else { return }
        mutateLiveState(for: sessionID) { state in
            state.queuedPrompts.removeAll()
            state.isQueuePaused = false
        }
    }

    /// Повторно запускает упавший или остановленный промпт по идентификатору его сообщения в ленте.
    func retryFailedTurn(sourceUserMessageID: UUID) async {
        guard let sessionID = activeManifest?.sessionID,
              let userMessage = messages.last(where: { $0.id == sourceUserMessageID && $0.role == .user })
        else {
            return
        }
        let attachmentURLs: [URL] = userMessage.attachments.compactMap { item in
            guard let path = item.artifactFilePath?.trimmedNonEmpty else { return nil }
            return URL(fileURLWithPath: path)
        }
        let submission = PromptTurnSubmission(
            prompt: userMessage.text,
            actorTag: userMessage.actorTag,
            resolvedMentions: userMessage.mentions,
            attachmentURLs: attachmentURLs
        )
        if liveStateBySessionID[sessionID]?.isTurnInFlight != true {
            mutateLiveState(for: sessionID) { $0.isQueuePaused = false }
            await submitTurn(submission, for: sessionID)
        } else {
            await enqueueOrSubmit(submission)
        }
    }

    // MARK: - Выполнение и отмена хода

    func submitTurn(_ submission: PromptTurnSubmission) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        await submitTurn(submission, for: sessionID)
    }

    func submitTurn(_ submission: PromptTurnSubmission, for sessionID: UUID) async {
        guard liveStateBySessionID[sessionID]?.isTurnInFlight != true else {
            return
        }
        let turnToken = prepareTurnSubmissionState(submission, for: sessionID)
        await executePreparedTurn(submission, turnToken: turnToken, for: sessionID)
    }

    func prepareTurnSubmissionState(
        _ submission: PromptTurnSubmission,
        for sessionID: UUID
    ) -> UUID {
        let turnToken = UUID()
        activeTurnTokenBySessionID[sessionID] = turnToken
        mutateLiveState(for: sessionID) { state in
            state.isTurnInFlight = true
            state.turnStartedAt = Date()
            state.streamingReasoningText = ""
            state.liveStreamingSteps = []
            state.liveTimelineEntries = []
            state.liveActorActivities = []
            if state.queuedPrompts.isEmpty {
                state.isQueuePaused = false
            }
            state.activeUserMessageID = submission.id
            state.pendingOptimisticUserMessageID = submission.id
            state.thinkingActorsByCode = [
                submission.actorTag.code: ChatActorThinkingState(
                    actorTag: submission.actorTag,
                    moduleSlot: .thinking
                )
            ]
        }
        if activeSessionID == sessionID {
            pendingGrillPayload = nil
            applyStickyTransitionForSlashSlug(
                submission.invokedSlashCommand?.explicitDescriptor?.slug,
                eventID: submission.id
            )
        }
        if activeSessionID == sessionID,
           !messages.contains(where: { $0.id == submission.id }) {
            let optimisticAttachments = submission.attachmentURLs.map { url in
                AgentArtifactItem(
                    fileName: url.lastPathComponent,
                    kind: .attachment,
                    actorTag: submission.actorTag,
                    artifactFilePath: url.path
                )
            }
            messages.append(
                ConversationMessage(
                    id: submission.id,
                    role: .user,
                    text: submission.prompt,
                    attachments: optimisticAttachments,
                    mentions: submission.resolvedMentions,
                    invokedSlashCommandSlug: submission.invokedSlashCommand?.explicitDescriptor?.slug,
                    actorTag: submission.actorTag,
                    deliveryStatus: .inProgress
                )
            )
        }
        userSubmitScrollNonce &+= 1
        return turnToken
    }

    func executePreparedTurn(
        _ submission: PromptTurnSubmission,
        turnToken: UUID,
        for sessionID: UUID
    ) async {
        do {
            await awaitPendingStickyDismissal(for: sessionID)
            let snapshot = try await port.submitTurn(sessionID, submission)
            guard activeTurnTokenBySessionID[sessionID] == turnToken else { return }
            activeTurnTokenBySessionID.removeValue(forKey: sessionID)
            mutateLiveState(for: sessionID) { $0.resetStreaming() }
            if activeSessionID == sessionID {
                applyTimelineSnapshot(snapshot)
                markActiveUserTurnCompletedIfNeeded()
            }
            await drainQueueIfPossible(for: sessionID)
        } catch {
            guard activeTurnTokenBySessionID[sessionID] == turnToken else { return }
            activeTurnTokenBySessionID.removeValue(forKey: sessionID)
            await handleSubmitTurnFailure(error, actorTag: submission.actorTag, sessionID: sessionID)
        }
    }

    func handleSubmitTurnFailure(
        _ error: any Error,
        actorTag: AgentActorTag,
        sessionID: UUID
    ) async {
        let isCancellation = error is CancellationError
        let formatted = formatError(error)
        let activeUserMsgID = liveStateBySessionID[sessionID]?.activeUserMessageID
            ?? (activeManifest?.sessionID == sessionID ? messages.last(where: { $0.role == .user })?.id : nil)
        let errorInfo = ConversationTurnErrorInfo(
            title: formatted,
            detail: error.localizedDescription == formatted ? nil : error.localizedDescription,
            isCancellation: isCancellation,
            sourceUserMessageID: activeUserMsgID,
            actorTag: actorTag
        )
        mutateLiveState(for: sessionID) { state in
            state.resetStreaming()
            state.isQueuePaused = !state.queuedPrompts.isEmpty
        }
        if activeManifest?.sessionID == sessionID {
            applyTurnFailureToTimeline(userMessageID: activeUserMsgID, errorInfo: errorInfo)
        }
        await port.persistTurnFailure(sessionID, activeUserMsgID, errorInfo)
    }

    func cancelTurn() async {
        guard let sessionID = activeSessionID else {
            resetStreamingState()
            return
        }
        await cancelActiveTurn(for: sessionID, pauseQueueIfNonEmpty: true)
    }

    func cancelActiveTurn(for sessionID: UUID, pauseQueueIfNonEmpty: Bool) async {
        let activeUserMsgID = liveStateBySessionID[sessionID]?.activeUserMessageID
            ?? (activeManifest?.sessionID == sessionID ? messages.last(where: { $0.role == .user })?.id : nil)
        activeTurnTokenBySessionID.removeValue(forKey: sessionID)
        await port.cancelTurn(sessionID)

        let errorInfo = ConversationTurnErrorInfo.userCancelled(
            sourceUserMessageID: activeUserMsgID,
            actorTag: selectedActorTag
        )
        mutateLiveState(for: sessionID) { state in
            state.isQueuePaused = pauseQueueIfNonEmpty ? !state.queuedPrompts.isEmpty : false
            state.resetStreaming()
        }
        if activeManifest?.sessionID == sessionID {
            applyTurnFailureToTimeline(userMessageID: activeUserMsgID, errorInfo: errorInfo)
        }
        await port.persistTurnFailure(sessionID, activeUserMsgID, errorInfo)
    }

    func applyTurnFailureToTimeline(
        userMessageID: UUID?,
        errorInfo: ConversationTurnErrorInfo,
        messageID: UUID = UUID()
    ) {
        let status: PromptTurnDeliveryStatus = errorInfo.isCancellation ? .cancelled : .failed
        if let userMessageID,
           let userIndex = messages.lastIndex(where: { $0.id == userMessageID && $0.role == .user }) {
            messages[userIndex].deliveryStatus = status
        }
        messages.append(
            ConversationMessage(
                id: messageID,
                role: .systemStatus,
                text: errorInfo.title,
                actorTag: errorInfo.actorTag,
                turnError: errorInfo
            )
        )
    }

    func markActiveUserTurnCompletedIfNeeded() {
        if let lastUserIndex = messages.lastIndex(where: { $0.role == .user }),
           messages[lastUserIndex].deliveryStatus == .inProgress {
            messages[lastUserIndex].deliveryStatus = .completed
        }
    }
}

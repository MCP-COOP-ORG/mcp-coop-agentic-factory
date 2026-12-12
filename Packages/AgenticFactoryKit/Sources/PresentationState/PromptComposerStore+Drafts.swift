// ABOUTME: PresentationState/PromptComposerStore+Drafts.swift
// ROLE: Переключение черновиков сессий, их LRU-ограничение в памяти и очистка при удалении сессии.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямые мутации ChatSessionStore.
// CONTEXT: Выделенное расширение PromptComposerStore в модуле PresentationState.

package import Domain
package import Foundation

private enum ComposerDraftCacheTokens {
    static let maxCachedDrafts = 24
    static let feedbackSeparator = "\n\n"
}

package extension PromptComposerStore {
    /// Увеличивает монотонный токен запроса фокуса клавиатуры в текстовом редакторе промпта.
    func requestEditorFocus() {
        editorFocusNonce &+= 1
    }

    /// Циклически переключает локальный режим разрешений композера с пропуском `.turbo`, если образ Micro-VM не готов.
    func cycleLocalPermissionMode(isMicroVMReady: Bool) {
        let availableModes = AgentLocalPermissionMode.allCases.filter { mode in
            isMicroVMReady || mode != .turbo
        }
        guard !availableModes.isEmpty else { return }
        let nextMode: AgentLocalPermissionMode = if let currentIndex = availableModes
            .firstIndex(of: localPermissionMode) {
            availableModes[(currentIndex + 1) % availableModes.count]
        } else {
            availableModes[0]
        }
        syncLocalPermissionMode(nextMode)
    }

    /// Сохраняет черновик уходящей сессии (или драфта нового чата), останавливает диктовку и загружает новый черновик.
    func switchSession(
        from previousSessionID: UUID?,
        to nextSessionID: UUID?,
        defaultPermissionMode: AgentLocalPermissionMode = .defaultValue
    ) {
        let outgoing = currentDraftSnapshot()
        if let previousSessionID {
            draftsBySessionID[previousSessionID] = outgoing
            recordDraftAccess(previousSessionID)
        } else {
            newChatDraft = outgoing
        }
        if let nextSessionID {
            recordDraftAccess(nextSessionID)
        }
        trimExcessDraftsIfNeeded(preserving: nextSessionID)
        if voiceState.isActive {
            voiceState = .idle
            Task { [port] in
                await port.stopVoiceRecording()
            }
        }
        activeSessionID = nextSessionID
        let restored: ComposerSessionDraft = if let nextSessionID {
            draftsBySessionID[nextSessionID] ?? ComposerSessionDraft(localPermissionMode: defaultPermissionMode)
        } else {
            newChatDraft
        }
        draftText = restored.draftText
        cursorUTF16Offset = restored.cursorUTF16Offset
        selectedMentions = restored.selectedMentions
        inlineInsertedMentionIDs = restored.inlineInsertedMentionIDs
        attachments = restored.attachments
        attachmentLimitExceededCount = nil
        localPermissionMode = restored.localPermissionMode
        dismissedTriggerSignature = nil
        speechAccumulator = PromptSpeechTranscriptAccumulator()
        lastErrorMessage = nil
        clearAutocompleteState()
        recomputeAutocompleteMatches()
    }

    /// Удаляет сохранённый черновик удалённой сессии (и сбрасывает `activeSessionID`, если она была активна).
    func evictSession(_ sessionID: UUID) {
        draftAccessOrder.removeAll { $0 == sessionID }
        if let evicted = draftsBySessionID.removeValue(forKey: sessionID) {
            cleanupTemporaryAttachments(evicted.attachments)
        }
        if activeSessionID == sessionID {
            activeSessionID = nil
        }
    }

    /// Добавляет структурированный текст фидбэка в черновик указанной сессии без потери набранного текста.
    func appendFeedbackDraft(_ feedbackText: String, for sessionID: UUID) {
        let trimmed = feedbackText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if activeSessionID == sessionID {
            let merged = mergeDraftText(existing: draftText, appended: trimmed)
            updateDraftText(merged, cursorUTF16Offset: merged.utf16.count)
            return
        }
        var stored = draftsBySessionID[sessionID] ?? ComposerSessionDraft()
        let merged = mergeDraftText(existing: stored.draftText, appended: trimmed)
        stored.draftText = merged
        stored.cursorUTF16Offset = merged.utf16.count
        draftsBySessionID[sessionID] = stored
        recordDraftAccess(sessionID)
        trimExcessDraftsIfNeeded(preserving: activeSessionID)
    }

    private func mergeDraftText(existing: String, appended: String) -> String {
        guard let nonEmptyExisting = existing.trimmedNonEmpty else {
            return appended
        }
        return nonEmptyExisting + ComposerDraftCacheTokens.feedbackSeparator + appended
    }

    private func currentDraftSnapshot() -> ComposerSessionDraft {
        ComposerSessionDraft(
            draftText: draftText,
            cursorUTF16Offset: cursorUTF16Offset,
            selectedMentions: selectedMentions,
            inlineInsertedMentionIDs: inlineInsertedMentionIDs,
            attachments: attachments,
            localPermissionMode: localPermissionMode
        )
    }

    private func recordDraftAccess(_ sessionID: UUID) {
        draftAccessOrder.removeAll { $0 == sessionID }
        draftAccessOrder.append(sessionID)
    }

    private func trimExcessDraftsIfNeeded(preserving pinnedSessionID: UUID?) {
        while draftsBySessionID.count > ComposerDraftCacheTokens.maxCachedDrafts {
            guard let victimID = draftAccessOrder.first(where: { $0 != pinnedSessionID })
                ?? draftsBySessionID.keys.first(where: { $0 != pinnedSessionID }) else {
                break
            }
            draftAccessOrder.removeAll { $0 == victimID }
            if let evicted = draftsBySessionID.removeValue(forKey: victimID) {
                cleanupTemporaryAttachments(evicted.attachments)
            }
        }
    }
}

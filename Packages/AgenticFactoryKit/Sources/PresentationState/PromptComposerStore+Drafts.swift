// ABOUTME: PresentationState/PromptComposerStore+Drafts.swift
// ROLE: Переключение черновиков сессий, их LRU-ограничение в памяти и очистка при удалении сессии.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямые мутации ChatSessionStore.
// CONTEXT: Выделенное расширение PromptComposerStore в модуле PresentationState.

package import Domain
package import Foundation

private enum ComposerDraftCacheTokens {
    static let maxCachedDrafts = 24
}

package extension PromptComposerStore {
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

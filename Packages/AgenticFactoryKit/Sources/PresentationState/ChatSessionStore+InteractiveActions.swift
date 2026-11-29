// ABOUTME: PresentationState/ChatSessionStore+InteractiveActions.swift
// ROLE: Действия подтверждения отката, отправки ответов интерактива и принятия предложений обучения в ChatSessionStore.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; побочные эффекты выполняются только через ChatSessionActionPort.
// CONTEXT: Расширение ChatSessionStore для интерактивных подтверждений и отката ходов диалога.

package import Domain
package import Foundation

package extension ChatSessionStore {
    func prepareUndoConfirmation(for messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID && $0.role == .user }) else {
            return
        }
        let targetMessage = messages[index]
        let hasChangesOnward = messages[index...].contains { $0.hasFileChangesInTurn }
        pendingUndoConfirmation = ConversationUndoConfirmationState(
            messageID: targetMessage.id,
            promptText: targetMessage.text,
            attachments: targetMessage.attachments,
            mentions: targetMessage.mentions,
            hasFileChangesFromTurnOnward: hasChangesOnward
        )
    }

    @discardableResult
    func confirmPendingUndo() async -> ConversationUndoConfirmationState? {
        guard let confirmation = pendingUndoConfirmation else { return nil }
        let succeeded = await rollbackToUserPrompt(
            userEventID: confirmation.messageID,
            revertFileChanges: confirmation.revertFileChanges
        )
        guard succeeded else { return nil }
        pendingUndoConfirmation = nil
        return confirmation
    }

    @discardableResult
    func rollbackToUserPrompt(
        userEventID: UUID,
        revertFileChanges: Bool
    ) async -> Bool {
        guard let sessionID = activeSessionID else { return false }
        let wasInFlight = liveStateBySessionID[sessionID]?.isTurnInFlight == true
            || activeTurnTokenBySessionID[sessionID] != nil
        if wasInFlight {
            activeTurnTokenBySessionID.removeValue(forKey: sessionID)
            await port.cancelTurn(sessionID)
            mutateLiveState(for: sessionID) { state in
                state.isQueuePaused = !state.queuedPrompts.isEmpty
                state.resetStreaming()
            }
        }
        do {
            let snapshot = try await port.rollbackToUserPrompt(
                sessionID,
                userEventID,
                selectedActorTag,
                revertFileChanges
            )
            mutateLiveState(for: sessionID) { state in
                state.pendingUndoConfirmation = nil
                state.resetStreaming()
            }
            if activeSessionID == sessionID {
                applyTimelineSnapshot(snapshot)
            }
            return true
        } catch {
            return false
        }
    }

    func submitGrillAnswers(
        selectedOptionID: String,
        customAnswer: String? = nil
    ) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        let targetActor = selectedActorTag
        let optionTitle = pendingGrillPayload?.options.first(where: { $0.id == selectedOptionID })?.title
            ?? selectedOptionID
        let extra = customAnswer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let previewPrompt = extra.isEmpty ? optionTitle : "\(optionTitle)\n\n\(extra)"
        let turnToken = prepareTurnSubmissionState(
            PromptTurnSubmission(prompt: previewPrompt, actorTag: targetActor),
            for: sessionID
        )
        do {
            let snapshot = try await port.submitGrillAnswers(
                sessionID,
                targetActor,
                selectedOptionID,
                customAnswer
            )
            guard activeTurnTokenBySessionID[sessionID] == turnToken else { return }
            activeTurnTokenBySessionID.removeValue(forKey: sessionID)
            mutateLiveState(for: sessionID) { $0.resetStreaming() }
            if activeManifest?.sessionID == sessionID {
                applyTimelineSnapshot(snapshot)
                markActiveUserTurnCompletedIfNeeded()
            }
            await drainQueueIfPossible(for: sessionID)
        } catch {
            guard activeTurnTokenBySessionID[sessionID] == turnToken else { return }
            activeTurnTokenBySessionID.removeValue(forKey: sessionID)
            await handleSubmitTurnFailure(error, actorTag: targetActor, sessionID: sessionID)
        }
    }

    @discardableResult
    func acceptLearnProposal(_ proposal: HarnessLearnProposal? = nil) async -> URL? {
        guard let sessionID = activeManifest?.sessionID,
              let resolvedProposal = proposal ?? pendingLearnProposal else {
            return nil
        }
        let targetMessageID = messages.last(where: { $0.role == .agent })?.id
        let targetActorTag = messages.last(where: { $0.id == targetMessageID })?.actorTag ?? selectedActorTag
        do {
            let savedURL = try await port.acceptLearnProposal(sessionID, resolvedProposal)
            mutateLiveState(for: sessionID) { state in
                if state.pendingLearnProposal?.id == resolvedProposal.id {
                    state.pendingLearnProposal = nil
                }
            }
            let outcome = ConversationInteractiveOutcome.learnDecision(
                kind: resolvedProposal.kind,
                slug: resolvedProposal.suggestedSlug,
                accepted: true
            )
            if activeManifest?.sessionID == sessionID {
                isInteractiveOverlayMinimized = false
                await recordInteractiveOutcome(outcome, for: targetMessageID)
            } else if let targetMessageID {
                try? await port.recordInteractiveOutcome(sessionID, targetMessageID, targetActorTag, outcome)
            }
            return savedURL
        } catch {
            return nil
        }
    }

    func awaitPendingStickyDismissal(for sessionID: UUID) async {
        guard let entry = stickyDismissTaskBySessionID.removeValue(forKey: sessionID) else {
            return
        }
        await entry.task.value
    }

    func applyStickyTransitionForSlashSlug(_ slug: String?, eventID: UUID) {
        guard let slug else { return }
        if slug == BuiltInSlashCommandKind.plan.rawValue {
            activeStickyMode = SessionStickySlashMode(
                commandKind: .plan,
                slug: slug,
                activatedAtTurnMessageID: eventID,
                blocksMutatingTools: true
            )
            pendingPlanConfirmationMessageID = nil
        } else if slug == BuiltInSlashCommandKind.grillMe.rawValue {
            activeStickyMode = SessionStickySlashMode(
                commandKind: .grillMe,
                slug: slug,
                activatedAtTurnMessageID: eventID,
                blocksMutatingTools: true
            )
            pendingPlanConfirmationMessageID = nil
        } else if slug == BuiltInSlashCommandKind.goal.rawValue {
            activeStickyMode = nil
            pendingPlanConfirmationMessageID = nil
        }
    }
}

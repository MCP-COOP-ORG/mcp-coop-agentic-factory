// ABOUTME: PresentationState/ChatSessionStore+InteractiveActions.swift
// ROLE: Действия подтверждения отката, отправки ответов интерактива и принятия предложений обучения в ChatSessionStore.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; побочные эффекты выполняются только через ChatSessionActionPort.
// CONTEXT: Расширение ChatSessionStore для интерактивных подтверждений и отката ходов диалога.

package import Domain
package import Foundation

package extension ChatSessionStore {
    // periphery:ignore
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

    // periphery:ignore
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
        guard let sessionID = activeManifest?.sessionID else { return false }
        lastErrorMessage = nil
        do {
            let snapshot = try await port.rollbackToUserPrompt(
                sessionID,
                userEventID,
                selectedActorTag,
                revertFileChanges
            )
            applyTimelineSnapshot(snapshot)
            pendingUndoConfirmation = nil
            resetStreamingState()
            return true
        } catch {
            lastErrorMessage = formatError(error)
            return false
        }
    }

    func submitGrillAnswers(
        selectedOptionID: String,
        customAnswer: String? = nil
    ) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        isTurnInFlight = true
        turnStartedAt = Date()
        lastErrorMessage = nil
        do {
            let snapshot = try await port.submitGrillAnswers(
                sessionID,
                selectedActorTag,
                selectedOptionID,
                customAnswer
            )
            applyTimelineSnapshot(snapshot)
            resetStreamingState()
        } catch {
            resetStreamingState()
            lastErrorMessage = formatError(error)
        }
    }

    @discardableResult
    func acceptLearnProposal(_ proposal: HarnessLearnProposal? = nil) async -> URL? {
        guard let sessionID = activeManifest?.sessionID,
              let resolvedProposal = proposal ?? pendingLearnProposal else {
            return nil
        }
        lastErrorMessage = nil
        do {
            let savedURL = try await port.acceptLearnProposal(sessionID, resolvedProposal)
            if pendingLearnProposal?.id == resolvedProposal.id {
                pendingLearnProposal = nil
                isInteractiveOverlayMinimized = false
            }
            await recordInteractiveOutcome(
                .learnDecision(kind: resolvedProposal.kind, slug: resolvedProposal.suggestedSlug, accepted: true),
                for: messages.last(where: { $0.role == .agent })?.id
            )
            return savedURL
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }
}

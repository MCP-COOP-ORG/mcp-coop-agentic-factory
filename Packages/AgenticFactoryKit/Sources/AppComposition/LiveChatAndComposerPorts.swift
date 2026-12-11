// ABOUTME: AppComposition/LiveChatAndComposerPorts.swift
// ROLE: Боевые адаптеры ChatSessionActionPort и PromptComposerActionPort поверх AgentKernel, RuntimeTurnOrchestrator и живых сигналов Pipeline.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Связывает отправку промпта и стриминг шагов с ChatSessionStore и живой активностью пульта Pipeline в OrchestrationStore.

import DesignSystem
import Domain
import EngineRuntime
import Foundation
import PresentationState

/// Фабрики боевых адаптеров диалогового таймлайна, потоковых ходов и композитора промпта.
enum LiveChatAndComposerPorts {
    enum Tokens {
        static let grillReplySeparator = "\n\n"
        static let rootPathPrefix = "/"
    }

    static func makeChatSessionPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ChatSessionActionPort {
        ChatSessionActionPort(
            loadTimeline: { try await buildTimelineSnapshot(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                actorTag: $1
            ) },
            submitTurn: { try await executeLiveTurn(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                submission: $1
            ) },
            cancelTurn: makeCancelTurnHandler(services: services, coordinator: coordinator),
            rollbackToUserPrompt: makeRollbackHandler(services: services, coordinator: coordinator),
            submitGrillAnswers: makeGrillHandler(services: services, coordinator: coordinator),
            acceptLearnProposal: { try await handleAcceptLearnProposal(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                proposal: $1
            ) },
            dismissStickyMode: makeDismissStickyModeHandler(services: services),
            revealInFinder: { handleRevealInFinder(services: services, coordinator: coordinator, filePath: $0) },
            openLiveBrowser: {
                if let sessionID = coordinator.workbench?.projects.selectedSessionID {
                    coordinator.workbench?.modalRouter.present(.browserTakeover(sessionID: sessionID))
                }
            },
            restoreDraftAfterUndo: { confirmation in
                coordinator.workbench?.promptComposer.restoreDraft(from: confirmation)
                coordinator.workbench?.orchestration.recordUndoRollback()
            },
            restoreQueuedDraft: { item in
                coordinator.workbench?.promptComposer.restoreDraft(from: item)
            },
            persistTurnFailure: { sessionID, userEventID, error in
                await persistTurnFailureOffMainActor(
                    sessionEventStore: services.sessionEventStore,
                    sessionID: sessionID,
                    userEventID: userEventID,
                    error: error
                )
            },
            rateAgentTurn: makeRateTurnHandler(services: services),
            recordInteractiveOutcome: makeInteractiveOutcomeHandler(services: services)
        )
    }

    private static func makeCancelTurnHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID) async -> Void {
        { sessionID in
            coordinator.workbench?.modalRouter.cancelEscalations(for: sessionID)
            services.turnOrchestrator.cancellationRegistry.cancelSession(sessionID)
            await services.speculativeRaceOrchestrator.cleanupRaces(for: sessionID)
            await services.kernel.cancelActiveTurnExecutions(sessionID: sessionID)
        }
    }

    private static func makeDismissStickyModeHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID) async -> Void {
        { sessionID in
            try? await recordStickyModeChangedOffMainActor(
                sessionEventStore: services.sessionEventStore,
                sessionID: sessionID,
                mode: nil
            )
        }
    }

    private static func makeRollbackHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, UUID, AgentActorTag, Bool) async throws -> ChatTimelineSnapshot {
        { sessionID, userEventID, actorTag, revertFileChanges in
            try await handleRollbackToUserPrompt(
                services: services,
                coordinator: coordinator,
                request: RollbackPromptRequest(
                    sessionID: sessionID,
                    userEventID: userEventID,
                    actorTag: actorTag,
                    revertFileChanges: revertFileChanges
                )
            )
        }
    }

    private static func makeGrillHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, AgentActorTag, String, String?) async throws -> ChatTimelineSnapshot {
        { sessionID, actorTag, selectedOptionID, customAnswer in
            try await handleSubmitGrillAnswers(
                services: services,
                coordinator: coordinator,
                request: GrillAnswersRequest(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    selectedOptionID: selectedOptionID,
                    customAnswer: customAnswer
                )
            )
        }
    }

    private static func makeRateTurnHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, UUID, AgentActorTag, AgentTurnTaskRating?) async throws -> Void {
        { sessionID, messageID, actorTag, rating in
            try await recordAgentTurnRatingOffMainActor(
                catalogService: services.catalogService, sessionID: sessionID,
                messageID: messageID, actorTag: actorTag, rating: rating
            )
        }
    }

    private static func makeInteractiveOutcomeHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, UUID, AgentActorTag, ConversationInteractiveOutcome) async throws -> Void {
        { sessionID, messageID, actorTag, outcome in
            try await recordInteractiveOutcomeOffMainActor(
                catalogService: services.catalogService, sessionID: sessionID,
                actorTag: actorTag, messageID: messageID, outcome: outcome
            )
        }
    }

    static func makePromptComposerPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> PromptComposerActionPort {
        PromptComposerActionPort(
            loadAutocompleteCatalogs: { sessionID in
                await handleLoadAutocompleteCatalogs(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID
                )
            },
            pickAttachmentFiles: { mode in
                services.workspaceSystem.pickContextFiles(mode: mode).map { fileURL in
                    ComposerAttachmentDraft(fileURL: fileURL)
                }
            },
            cleanupTemporaryAttachment: { fileURL in
                await removeTemporaryAttachmentFile(at: fileURL)
            },
            startVoiceRecording: { onSegment in
                services.activeVoiceTranscriptionTask?.cancel()
                let stream = services.speechService.startTranscribing(
                    preferredLocale: services.languageManager.activeLocale,
                    contextualStrings: []
                )
                services.activeVoiceTranscriptionTask = Task {
                    do {
                        for try await segment in stream {
                            guard !Task.isCancelled else { break }
                            onSegment(segment)
                        }
                    } catch {
                        if !Task.isCancelled {
                            coordinator.workbench?.promptComposer.applyVoiceFailure(error)
                        }
                    }
                }
            },
            stopVoiceRecording: {
                services.activeVoiceTranscriptionTask?.cancel()
                services.activeVoiceTranscriptionTask = nil
                await services.speechService.stopTranscribing()
            },
            persistLocalPermissionMode: { sessionID, mode in
                guard !Task.isCancelled, let updated = await persistLocalPermissionModeOffMainActor(
                    kernel: services.kernel,
                    sessionID: sessionID,
                    mode: mode
                ), !Task.isCancelled else { return }
                coordinator.workbench?.projects.upsertSessionManifest(updated)
            }
        )
    }

    @concurrent
    private static func removeTemporaryAttachmentFile(at fileURL: URL) async {
        try? FileManager.default.removeItem(at: fileURL)
    }

    @concurrent
    private nonisolated static func persistLocalPermissionModeOffMainActor(
        kernel: AgentKernel,
        sessionID: UUID,
        mode: AgentLocalPermissionMode
    ) async -> AgentSessionManifest? {
        try? await kernel.updateSessionManifest(sessionID: sessionID) { manifest in
            var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
            workspace.localPermissionMode = mode
            manifest.workspaceSnapshot = workspace
        }
    }
}

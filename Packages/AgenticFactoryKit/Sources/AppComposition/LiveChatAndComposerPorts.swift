// ABOUTME: AppComposition/LiveChatAndComposerPorts.swift
// ROLE: Боевые адаптеры ChatSessionActionPort и PromptComposerActionPort поверх AgentKernel, RuntimeTurnOrchestrator и живых сигналов Pipeline.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Связывает отправку промпта и стриминг шагов с ChatSessionStore и живой активностью пульта Pipeline в OrchestrationStore.

package import PresentationState
import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
import SystemHarness

/// Фабрики боевых адаптеров диалогового таймлайна, потоковых ходов и композитора промпта.
package enum LiveChatAndComposerPorts {
    private enum Tokens {
        static let compactSlashPrefix = "/compact"
        static let compactSlashSpace = " "
        static let grillReplySeparator = "\n\n"
        static let rootPathPrefix = "/"
    }

    package static func makeChatSessionPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ChatSessionActionPort {
        ChatSessionActionPort(
            loadTimeline: { sessionID, actorTag in
                try await buildTimelineSnapshot(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID,
                    actorTag: actorTag
                )
            },
            submitTurn: { sessionID, submission in
                try await executeLiveTurn(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID,
                    submission: submission
                )
            },
            cancelTurn: { sessionID in
                services.turnOrchestrator.cancellationRegistry.cancelSession(sessionID)
                await services.kernel.cancelAllActiveTurnExecutions()
            },
            rollbackToUserPrompt: { sessionID, userEventID, actorTag, revertFileChanges in
                if let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) {
                    await services.activateSessionInKernel(manifest)
                }
                try await services.kernel.rollbackToUserPrompt(
                    eventID: userEventID,
                    actorTag: actorTag,
                    revertFileChanges: revertFileChanges
                )
                if revertFileChanges {
                    await coordinator.workbench?.orchestration.refreshContextGraph()
                }
                return try await buildTimelineSnapshot(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID,
                    actorTag: actorTag
                )
            },
            submitGrillAnswers: { sessionID, actorTag, selectedOptionID, customAnswer in
                let currentMessages = coordinator.workbench?.chatSession.messages ?? []
                if let lastAgentMessage = currentMessages.last(where: { $0.grillQuestionPayload != nil }) {
                    try? await services.catalogService.updateSelectedGrillOption(
                        sessionID: sessionID,
                        actorTag: actorTag,
                        messageID: lastAgentMessage.id,
                        selectedOptionID: selectedOptionID
                    )
                }

                let optionLabel = coordinator.workbench?.chatSession.pendingGrillPayload?.options
                    .first(where: { $0.id == selectedOptionID })?.title ?? selectedOptionID
                let extra = customAnswer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let composedReply = extra.isEmpty
                    ? optionLabel
                    : optionLabel + Tokens.grillReplySeparator + extra

                return try await executeLiveTurn(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID,
                    submission: PromptTurnSubmission(prompt: composedReply, actorTag: actorTag)
                )
            },
            acceptLearnProposal: { sessionID, proposal in
                let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID)
                let targetScope: HarnessScope = manifest?.projectID != nil ? .local : .global
                let outcome = try await services.slashAndMentionService.persistLearnProposal(
                    proposal,
                    targetScope: targetScope,
                    workspaceAuthority: manifest?.authority,
                    kernel: services.kernel
                )
                await coordinator.workbench?.orchestration.loadOrchestration(for: sessionID)
                return outcome.writeResult.writtenFileURL
            },
            compactSession: { sessionID, actorTag, focusInstruction in
                let focus = focusInstruction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let rawCommand = focus.isEmpty
                    ? Tokens.compactSlashPrefix
                    : Tokens.compactSlashPrefix + Tokens.compactSlashSpace + focus
                return try await runCompactionCommand(
                    services: services,
                    coordinator: coordinator,
                    sessionID: sessionID,
                    actorTag: actorTag,
                    rawPrompt: rawCommand
                )
            },
            revealInFinder: { filePath in
                let baseURL = coordinator.workbench?.chatSession.activeManifest?.authority.rootDirectoryURL
                let targetURL: URL = if filePath.hasPrefix(Tokens.rootPathPrefix) {
                    URL(fileURLWithPath: filePath)
                } else if let baseURL {
                    baseURL.appendingPathComponent(filePath)
                } else {
                    URL(fileURLWithPath: filePath)
                }
                services.workspaceSystem.revealInFinder(url: targetURL)
            },
            openLiveBrowser: {
                if let sessionID = coordinator.workbench?.projects.selectedSessionID {
                    coordinator.workbench?.modalRouter.present(.browserTakeover(sessionID: sessionID))
                }
            },
            restoreDraftAfterUndo: { confirmation in
                coordinator.workbench?.promptComposer.restoreDraft(from: confirmation)
                coordinator.workbench?.orchestration.recordUndoRollback()
            },
            rateAgentTurn: { sessionID, messageID, actorTag, rating in
                try await LiveChatAndComposerPorts.recordAgentTurnRatingOffMainActor(
                    catalogService: services.catalogService,
                    sessionID: sessionID,
                    messageID: messageID,
                    actorTag: actorTag,
                    rating: rating
                )
            },
            recordInteractiveOutcome: { sessionID, messageID, actorTag, outcome in
                try await LiveChatAndComposerPorts.recordInteractiveOutcomeOffMainActor(
                    catalogService: services.catalogService,
                    sessionID: sessionID,
                    actorTag: actorTag,
                    messageID: messageID,
                    outcome: outcome
                )
            }
        )
    }

    package static func makePromptComposerPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> PromptComposerActionPort {
        PromptComposerActionPort(
            loadAutocompleteCatalogs: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let orchestrationMatchesSession = coordinator.workbench?.orchestration.activeSessionID == sessionID
                let cachedHarness = orchestrationMatchesSession
                    ? coordinator.workbench?.orchestration.harnessCatalog
                    : nil
                let cachedContextGraph = orchestrationMatchesSession
                    ? coordinator.workbench?.orchestration.contextGraph
                    : nil
                let disabledIDs = coordinator.workbench?.orchestration.disabledHarnessIDs ?? []
                let mcpResources = (coordinator.workbench?.orchestration.mcpSnapshotsByServerID ?? [:])
                    .values
                    .flatMap(\.discoveredResources)
                let changedFiles = coordinator.workbench?.sourceControl.changedFiles ?? []
                let unpushedCommits = coordinator.workbench?.sourceControl.unpushedCommits ?? []
                let sessionArtifacts = coordinator.workbench?.diagnostics.artifacts ?? []

                let built = await buildAutocompleteOffMainActor(
                    authority: authority,
                    homeDirectoryURL: services.homeDirectoryURL,
                    cachedHarness: cachedHarness,
                    cachedContextGraph: cachedContextGraph,
                    disabledIDs: disabledIDs,
                    contextGraphMode: services.profileStore.contextGraphMode,
                    changedFiles: changedFiles,
                    unpushedCommits: unpushedCommits,
                    sessionArtifacts: sessionArtifacts,
                    mcpResources: mcpResources,
                    harnessScanner: services.harnessScanner,
                    contextGraphScanner: services.contextGraphScanner,
                    slashAndMentionService: services.slashAndMentionService
                )
                return PromptAutocompleteCatalogs(
                    slashCommands: built.slashCommands,
                    atMentions: built.atMentions
                )
            },
            pickAttachmentFiles: { mode in
                services.workspaceSystem.pickContextFiles(mode: mode).map { fileURL in
                    let byteCount = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    return ComposerAttachmentDraft(fileURL: fileURL, mode: mode, byteCount: byteCount)
                }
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
                        // Остановка микрофонного потока управляется SpeechAnalyzerService.
                    }
                }
            },
            stopVoiceRecording: {
                services.activeVoiceTranscriptionTask?.cancel()
                services.activeVoiceTranscriptionTask = nil
                await services.speechService.stopTranscribing()
            }
        )
    }

    // MARK: - Приватная оркестрация живого хода и компактизации

    private static func buildTimelineSnapshot(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> ChatTimelineSnapshot {
        let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID)
        if let manifest {
            await services.activateSessionInKernel(manifest)
        }
        let payload = try await loadTimelinePayloadOffMainActor(
            sessionID: sessionID,
            actorTag: actorTag,
            catalogService: services.catalogService,
            sessionEventStore: services.sessionEventStore,
            slashAndMentionService: services.slashAndMentionService
        )
        return ChatTimelineSnapshot(
            manifest: manifest,
            messages: payload.messages,
            events: payload.events,
            activeStickyMode: payload.stickyMode
        )
    }

    private static func executeLiveTurn(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        submission: PromptTurnSubmission
    ) async throws -> ChatTimelineSnapshot {
        guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        await services.activateSessionInKernel(manifest)

        let ingestedAttachments = try await submission.attachmentURLs.isEmpty
            ? []
            : (services.kernel.attachContextFiles(
                submission.attachmentURLs,
                actorTag: submission.actorTag
            )).acceptedArtifacts

        let harnessCatalog = coordinator.workbench?.orchestration.harnessCatalog
            ?? services.harnessScanner.scanHarness(
                workspaceAuthority: manifest.authority,
                homeDirectoryURL: services.homeDirectoryURL
            )
        let disabledHarnessIDs = coordinator.workbench?.orchestration.disabledHarnessIDs ?? []
        let currentSticky = coordinator.workbench?.chatSession.activeStickyMode
        let parsedSlash = submission.invokedSlashCommand ?? services.slashAndMentionService.parseSlashInput(
            prompt: submission.prompt,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            activeStickyMode: currentSticky
        )

        if parsedSlash.explicitDescriptor?.source == .systemHarness(.compact) {
            return try await runCompactionCommand(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                actorTag: submission.actorTag,
                rawPrompt: submission.prompt
            )
        }

        let agentCatalog = (try? services.agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        let modelCatalog = (try? services.modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        let contextGraph = coordinator.workbench?.orchestration.contextGraph
            ?? services.contextGraphScanner.scanContextGraph(workspaceAuthority: manifest.authority)
        let project = services.resolveProject(
            for: manifest,
            fallbackProjects: coordinator.workbench?.projects.projects ?? []
        )

        let turnInput = RuntimeTurnOrchestrationInput(
            prompt: submission.prompt,
            actorTag: submission.actorTag,
            engineeringMode: services.profileStore.engineeringMode,
            rateLimitMode: services.profileStore.apiRateLimitMode,
            localPermissionMode: coordinator.workbench?.promptComposer.localPermissionMode ?? manifest
                .workspaceSnapshot?.localPermissionMode ?? .defaultValue,
            contextGraphMode: services.profileStore.contextGraphMode,
            contextGraph: contextGraph,
            agentCatalog: agentCatalog,
            modelCatalog: modelCatalog,
            harnessCatalog: harnessCatalog,
            mcpSnapshots: Array((coordinator.workbench?.orchestration.mcpSnapshotsByServerID ?? [:]).values),
            attachments: ingestedAttachments,
            mentions: submission.resolvedMentions,
            contextSupplement: services.artifactStore.buildPromptContextSupplement(for: ingestedAttachments),
            parsedSlashInvocation: parsedSlash,
            activeStickyModesByAgentCode: currentSticky.map { [submission.actorTag.code: $0] } ?? [:],
            disabledHarnessIDsByAgentCode: disabledHarnessIDs.isEmpty
                ? [:]
                : [submission.actorTag.code: disabledHarnessIDs.sorted()],
            projectID: manifest.projectID,
            projectName: project?.name ?? SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
            existingChangedFiles: coordinator.workbench?.sourceControl.changedFiles ?? []
        )

        let targetActor = submission.actorTag
        let callbacks = AgentKernelTurnCallbacks(
            onActiveModuleChanged: { @Sendable [weak coordinator] actor, moduleKind in
                await MainActor.run {
                    if actor == targetActor {
                        coordinator?.workbench?.chatSession.setActiveModuleSlot(moduleKind)
                    }
                    if let orchestration = coordinator?.workbench?.orchestration {
                        var activity = orchestration.liveActivity
                        activity.isMainAgentWorking = true
                        activity.setActiveModule(moduleKind, for: actor)
                        orchestration.applyLiveActivity(activity)
                    }
                }
            },
            onChunkEmitted: { @Sendable [weak coordinator] actor, chunk in
                await MainActor.run {
                    guard actor == targetActor else { return }
                    coordinator?.workbench?.chatSession.appendStreamingChunk(chunk)
                }
            },
            onStepStarted: { @Sendable [weak coordinator] actor, step in
                var stamped = step
                stamped.actorTag = actor
                if stamped.startedAt == nil {
                    stamped.startedAt = Date()
                }
                let finalStep = stamped
                await MainActor.run {
                    coordinator?.workbench?.chatSession.upsertLiveStreamingStep(finalStep)
                    if let workbench = coordinator?.workbench {
                        syncHarnessActivity(
                            from: workbench.chatSession.liveStreamingSteps,
                            into: workbench.orchestration
                        )
                    }
                }
            },
            onStepCompleted: { @Sendable [weak coordinator] actor, step in
                var stamped = step
                stamped.actorTag = actor
                if stamped.completedAt == nil {
                    stamped.completedAt = Date()
                }
                let finalStep = stamped
                await MainActor.run {
                    coordinator?.workbench?.chatSession.upsertLiveStreamingStep(finalStep)
                    if let workbench = coordinator?.workbench {
                        syncHarnessActivity(
                            from: workbench.chatSession.liveStreamingSteps,
                            into: workbench.orchestration
                        )
                    }
                }
            },
            onTelemetryUpdated: { @Sendable [weak coordinator, services] _ in
                let snapshots = await services.kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
                await MainActor.run {
                    for snapshot in snapshots.values {
                        coordinator?.workbench?.orchestration.applyTelemetry(snapshot)
                    }
                }
            }
        )

        var initialActivity = PipelineLiveActivityState(isMainAgentWorking: true)
        initialActivity.setActiveModule(.thinking, for: targetActor)
        coordinator.workbench?.orchestration.applyLiveActivity(initialActivity)
        defer {
            coordinator.workbench?.orchestration.resetLiveActivity()
        }
        let outcome = try await services.turnOrchestrator.executeTurn(turnInput, callbacks: callbacks)
        if case let .completedOnline(_, _, turnResult, _) = outcome,
           let proposal = turnResult.extractedOutput?.learnProposal {
            coordinator.workbench?.chatSession.pendingLearnProposal = proposal
        }
        if let refreshed = try? await services.sessionEventStore.loadManifest(sessionID: sessionID) {
            coordinator.workbench?.projects.upsertSessionManifest(refreshed)
        }
        return try await buildTimelineSnapshot(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            actorTag: submission.actorTag
        )
    }

    private static func runCompactionCommand(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag,
        rawPrompt: String
    ) async throws -> ChatTimelineSnapshot {
        guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        await services.activateSessionInKernel(manifest)

        let harnessCatalog = services.harnessScanner.scanHarness(
            workspaceAuthority: manifest.authority,
            homeDirectoryURL: services.homeDirectoryURL
        )
        let parsed = services.slashAndMentionService.parseSlashInput(
            prompt: rawPrompt,
            harnessCatalog: harnessCatalog
        )
        let modelCatalog = (try? services.modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()

        let outcome = await services.slashAndMentionService.executeCompaction(
            sessionID: sessionID,
            actorTag: actorTag,
            parsedInvocation: parsed,
            candidateModels: modelCatalog.models,
            keychainStore: services.llmKeychainStore,
            rateLimitMode: services.profileStore.apiRateLimitMode,
            kernel: services.kernel
        )

        switch outcome {
        case .nothingToCompact, .compacted:
            return try await buildTimelineSnapshot(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                actorTag: actorTag
            )
        case let .noModelConfigured(diagnostic):
            throw LiveCompositionError.compactionFailed(
                AppStrings.diagnosticMessage(diagnostic, manager: services.languageManager)
            )
        case let .failed(reason):
            throw LiveCompositionError.compactionFailed(reason)
        }
    }

    private static func syncHarnessActivity(
        from steps: [ConversationAgentStepItem],
        into orchestration: OrchestrationStore
    ) {
        let runningSteps = steps.filter { $0.status == .running }
        var activity = orchestration.liveActivity
        var categories: Set<PipelineHarnessActivityCategory> = []
        for step in runningSteps {
            switch step.kind {
            case .externalHook:
                categories.insert(.hooks)
            case .custom:
                categories.insert(.mcp)
            default:
                break
            }
        }
        activity.activeHarnessCategories = categories
        activity.activeStepTitle = runningSteps.last.map { $0.targetLabel ?? $0.title }
        orchestration.applyLiveActivity(activity)
    }
}

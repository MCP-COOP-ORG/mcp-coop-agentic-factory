// ABOUTME: AppComposition/LiveChatAndComposerPorts+Execution.swift
// ROLE: Хелперы выполнения живого хода, компактизации, отката и загрузки автодополнения чата.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Выделенное расширение LiveChatAndComposerPorts для удержания размера файлов в пределах лимита.

import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
import PresentationState
import SystemHarness

extension LiveChatAndComposerPorts {
    // MARK: - Приватная оркестрация живого хода и компактизации

    static func buildTimelineSnapshot(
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

    static func executeLiveTurn(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        submission: PromptTurnSubmission
    ) async throws -> ChatTimelineSnapshot {
        guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        await services.activateSessionInKernel(manifest)

        let harnessCatalog = coordinator.workbench?.orchestration.harnessCatalog
            ?? services.harnessScanner.scanHarness(
                workspaceAuthority: manifest.authority,
                homeDirectoryURL: services.homeDirectoryURL
            )
        let parsedSlash = resolveSlashInvocation(
            services: services,
            coordinator: coordinator,
            submission: submission,
            harnessCatalog: harnessCatalog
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

        let turnInput = try await buildTurnOrchestrationInput(
            services: services,
            coordinator: coordinator,
            manifest: manifest,
            submission: submission,
            harnessCatalog: harnessCatalog,
            parsedSlash: parsedSlash
        )
        let targetActor = submission.actorTag
        let callbacks = makeTurnCallbacks(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            targetActor: targetActor
        )

        var initialActivity = PipelineLiveActivityState(isMainAgentWorking: true)
        initialActivity.setActiveModule(.thinking, for: targetActor)
        coordinator.workbench?.orchestration.applyLiveActivity(initialActivity)
        defer {
            coordinator.workbench?.orchestration.resetLiveActivity()
        }
        let outcome = try await services.turnOrchestrator.executeTurn(turnInput, callbacks: callbacks)
        return try await finalizeTurnOutcome(
            outcome: outcome,
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            actorTag: submission.actorTag
        )
    }

    private static func finalizeTurnOutcome(
        outcome: RuntimeTurnOrchestrationOutcome,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> ChatTimelineSnapshot {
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
            actorTag: actorTag
        )
    }

    // swiftlint:disable:next function_parameter_count
    static func buildTurnOrchestrationInput(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        manifest: AgentSessionManifest,
        submission: PromptTurnSubmission,
        harnessCatalog: HarnessCatalogSnapshot,
        parsedSlash: ParsedSlashCommandInvocation
    ) async throws -> RuntimeTurnOrchestrationInput {
        let ingestedAttachments = try await submission.attachmentURLs.isEmpty
            ? []
            : (services.kernel.attachContextFiles(
                submission.attachmentURLs,
                actorTag: submission.actorTag
            )).acceptedArtifacts
        let disabledHarnessIDs = coordinator.workbench?.orchestration.disabledHarnessIDs ?? []
        let currentSticky = coordinator.workbench?.chatSession.activeStickyMode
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

        return RuntimeTurnOrchestrationInput(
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
    }

    static func makeTurnCallbacks(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        targetActor: AgentActorTag
    ) -> AgentKernelTurnCallbacks {
        AgentKernelTurnCallbacks(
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
                await handleStepEvent(coordinator: coordinator, actor: actor, step: step, isStart: true)
            },
            onStepCompleted: { @Sendable [weak coordinator] actor, step in
                await handleStepEvent(coordinator: coordinator, actor: actor, step: step, isStart: false)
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
    }

    // swiftlint:disable:next function_parameter_count
    static func handleRollbackToUserPrompt(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        userEventID: UUID,
        actorTag: AgentActorTag,
        revertFileChanges: Bool
    ) async throws -> ChatTimelineSnapshot {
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
    }

    // swiftlint:disable:next function_parameter_count
    static func handleSubmitGrillAnswers(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag,
        selectedOptionID: String,
        customAnswer: String?
    ) async throws -> ChatTimelineSnapshot {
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
        let composedReply = extra.isEmpty ? optionLabel : optionLabel + Tokens.grillReplySeparator + extra
        return try await executeLiveTurn(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            submission: PromptTurnSubmission(prompt: composedReply, actorTag: actorTag)
        )
    }

    static func handleAcceptLearnProposal(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        proposal: HarnessLearnProposal
    ) async throws -> URL {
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
    }

    static func handleRevealInFinder(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        filePath: String
    ) {
        let baseURL = coordinator.workbench?.chatSession.activeManifest?.authority.rootDirectoryURL
        let targetURL: URL = if filePath.hasPrefix(Tokens.rootPathPrefix) {
            URL(fileURLWithPath: filePath)
        } else if let baseURL {
            baseURL.appendingPathComponent(filePath)
        } else {
            URL(fileURLWithPath: filePath)
        }
        services.workspaceSystem.revealInFinder(url: targetURL)
    }

    static func handleLoadAutocompleteCatalogs(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?
    ) async -> PromptAutocompleteCatalogs {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        let orchestrationMatchesSession = coordinator.workbench?.orchestration.activeSessionID == sessionID
        let cachedHarness = orchestrationMatchesSession ? coordinator.workbench?.orchestration.harnessCatalog : nil
        let cachedContextGraph = orchestrationMatchesSession ? coordinator.workbench?.orchestration.contextGraph : nil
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
        return PromptAutocompleteCatalogs(slashCommands: built.slashCommands, atMentions: built.atMentions)
    }

    static func runCompactionCommand(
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

    static func syncHarnessActivity(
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

    static func handleCompactSession(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag,
        focusInstruction: String?
    ) async throws -> ChatTimelineSnapshot {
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
    }

    private static func resolveSlashInvocation(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        submission: PromptTurnSubmission,
        harnessCatalog: HarnessCatalogSnapshot
    ) -> ParsedSlashCommandInvocation {
        if let explicit = submission.invokedSlashCommand {
            return explicit
        }
        let disabledHarnessIDs = coordinator.workbench?.orchestration.disabledHarnessIDs ?? []
        let currentSticky = coordinator.workbench?.chatSession.activeStickyMode
        return services.slashAndMentionService.parseSlashInput(
            prompt: submission.prompt,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            activeStickyMode: currentSticky
        )
    }

    private static func handleStepEvent(
        coordinator: WorkbenchCoordinatorBox?,
        actor: AgentActorTag,
        step: ConversationAgentStepItem,
        isStart: Bool
    ) async {
        var stamped = step
        stamped.actorTag = actor
        if isStart {
            if stamped.startedAt == nil {
                stamped.startedAt = Date()
            }
        } else if stamped.completedAt == nil {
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
    }
}

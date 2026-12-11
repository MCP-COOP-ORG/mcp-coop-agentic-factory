// ABOUTME: AppComposition/LiveChatAndComposerPorts+Execution.swift
// ROLE: Хелперы выполнения живого хода, компактизации, отката и загрузки автодополнения чата.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Оркестрирует выполнение ходов диалога, сжатие контекста и вызов инструментов через AgentKernel.

import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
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
            await services.ensureSessionBootstrapped(manifest)
        }
        let payload = try await loadTimelinePayloadOffMainActor(
            sessionID: sessionID,
            actorTag: actorTag,
            catalogService: services.catalogService,
            sessionEventStore: services.sessionEventStore,
            slashAndMentionService: services.slashAndMentionService,
            proceedPromptLiterals: [AppStrings.Chat.planProceedPrompt(manager: services.languageManager)]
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
        let uiSnapshot = captureTurnUISnapshot(coordinator: coordinator, sessionID: sessionID)
        guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        await services.ensureSessionBootstrapped(manifest)
        let effectiveManifest = try await resolveEffectiveTurnManifest(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            baseManifest: manifest
        )

        let harnessCatalog = await resolveHarnessCatalog(
            cached: uiSnapshot.harnessCatalog, services: services, authority: effectiveManifest.authority
        )
        let parsedSlash = resolveSlashInvocation(
            services: services, submission: submission, harnessCatalog: harnessCatalog, uiSnapshot: uiSnapshot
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

        #if DEBUG
            if let demoSnapshot = try await UIDemoSeedOfflineTurnMock.handleDemoTurnIfNeeded(
                services: services, coordinator: coordinator, sessionID: sessionID, submission: submission
            ) {
                return demoSnapshot
            }
        #endif

        let turnInput = try await buildTurnOrchestrationInput(
            services: services,
            context: TurnInputBuildContext(
                manifest: effectiveManifest,
                submission: submission,
                harnessCatalog: harnessCatalog,
                parsedSlash: parsedSlash,
                uiSnapshot: uiSnapshot
            )
        )
        return try await runOrchestratedTurn(
            turnInput: turnInput, services: services, coordinator: coordinator,
            sessionID: sessionID, actorTag: submission.actorTag
        )
    }

    private static func resolveHarnessCatalog(
        cached: HarnessCatalogSnapshot?,
        services: RuntimeServiceGraph,
        authority: WorkspaceAuthority
    ) async -> HarnessCatalogSnapshot {
        if let cached {
            return cached
        }
        return await scanHarnessOffMainActor(
            harnessScanner: services.harnessScanner,
            workspaceAuthority: authority,
            homeDirectoryURL: services.homeDirectoryURL
        )
    }

    private static func runOrchestratedTurn(
        turnInput: RuntimeTurnOrchestrationInput,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> ChatTimelineSnapshot {
        let callbacks = AgentKernelTurnCallbacks()
        var initialActivity = PipelineLiveActivityState(isMainAgentWorking: true)
        initialActivity.setActiveModule(.thinking, for: actorTag)
        coordinator.workbench?.orchestration.applyLiveActivity(initialActivity, for: sessionID)
        defer {
            coordinator.workbench?.orchestration.resetLiveActivity(for: sessionID)
        }
        let outcome = try await services.turnOrchestrator.executeTurn(turnInput, callbacks: callbacks)
        return try await finalizeTurnOutcome(
            outcome: outcome,
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            actorTag: actorTag
        )
    }

    private static func resolveEffectiveTurnManifest(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        baseManifest: AgentSessionManifest
    ) async throws -> AgentSessionManifest {
        guard let isolatedManifest = try await services.kernel.ensureIsolatedSnapshotIfProjectCheckoutBusy(
            sessionID: sessionID
        ) else {
            return baseManifest
        }
        coordinator.workbench?.projects.upsertSessionManifest(isolatedManifest)
        if coordinator.workbench?.projects.selectedSessionID == sessionID {
            await coordinator.workbench?.sourceControl.scanChanges(sessionID: sessionID)
        }
        return isolatedManifest
    }

    private static func finalizeTurnOutcome(
        outcome: RuntimeTurnOrchestrationOutcome,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> ChatTimelineSnapshot {
        if let refreshed = try? await services.sessionEventStore.loadManifest(sessionID: sessionID) {
            coordinator.workbench?.projects.upsertSessionManifest(refreshed)
        }
        switch outcome {
        case let .completedOnline(_, _, turnResult, _):
            if turnResult.wasCancelled {
                throw CancellationError()
            }
            if case let .failed(errorMessage) = turnResult.outcome {
                throw LiveCompositionError.turnFailed(errorMessage)
            }
            if let proposal = turnResult.extractedOutput?.learnProposal {
                coordinator.workbench?.chatSession.setPendingLearnProposal(proposal, sessionID: sessionID)
            }
        case let .acknowledgedOffline(_, _, diagnostic):
            throw LiveCompositionError.turnFailed(
                AppStrings.diagnosticMessage(diagnostic, manager: services.languageManager)
            )
        case let .blockedByHook(decisions):
            let reason = decisions.first(where: { !$0.isAllowed })?.reason ?? "Blocked by hook"
            throw LiveCompositionError.turnFailed(reason)
        }
        return try await buildTimelineSnapshot(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            actorTag: actorTag
        )
    }

    struct TurnInputBuildContext {
        let manifest: AgentSessionManifest
        let submission: PromptTurnSubmission
        let harnessCatalog: HarnessCatalogSnapshot
        let parsedSlash: ParsedSlashCommandInvocation
        let uiSnapshot: TurnUISnapshot
    }

    static func buildTurnOrchestrationInput(
        services: RuntimeServiceGraph,
        context: TurnInputBuildContext
    ) async throws -> RuntimeTurnOrchestrationInput {
        let manifest = context.manifest
        let submission = context.submission
        let uiSnapshot = context.uiSnapshot
        let ingestedAttachments = try await ingestSubmissionAttachmentsIfNeeded(
            services: services,
            sessionID: manifest.sessionID,
            submission: submission
        )
        let prepared = await prepareTurnResourcesOffMainActor(
            TurnPreparationOffloadInput(
                sessionID: manifest.sessionID,
                authority: manifest.authority,
                projectID: manifest.projectID,
                fallbackProjects: uiSnapshot.fallbackProjects,
                cachedContextGraph: uiSnapshot.contextGraph,
                ingestedAttachments: ingestedAttachments,
                agentCatalogStore: services.agentCatalogStore,
                modelCatalogStore: services.modelCatalogStore,
                sessionEventStore: services.sessionEventStore,
                projectConfigStore: services.projectConfigStore,
                contextGraphScanner: services.contextGraphScanner,
                artifactStore: services.artifactStore,
                projectLessonStore: services.projectLessonStore,
                isLearnedGuardrailsInjectionEnabled: uiSnapshot.isLearnedGuardrailsInjectionEnabled
            )
        )
        let mcpSnapshots = if uiSnapshot.mcpSnapshots.isEmpty {
            await Array(services.mcpSessionPool.currentSnapshots().values)
        } else {
            uiSnapshot.mcpSnapshots
        }
        return assembleTurnOrchestrationInput(
            services: services,
            context: context,
            prepared: prepared,
            ingestedAttachments: ingestedAttachments,
            mcpSnapshots: mcpSnapshots
        )
    }

    private static func ingestSubmissionAttachmentsIfNeeded(
        services: RuntimeServiceGraph,
        sessionID: UUID,
        submission: PromptTurnSubmission
    ) async throws -> [AgentArtifactItem] {
        guard !submission.attachmentURLs.isEmpty else { return [] }
        return try await services.kernel.attachContextFiles(
            submission.attachmentURLs,
            sessionID: sessionID,
            actorTag: submission.actorTag
        ).acceptedArtifacts
    }

    private static func assembleTurnOrchestrationInput(
        services: RuntimeServiceGraph,
        context: TurnInputBuildContext,
        prepared: TurnPreparationPayload,
        ingestedAttachments: [AgentArtifactItem],
        mcpSnapshots: [MCPServerSessionSnapshot]
    ) -> RuntimeTurnOrchestrationInput {
        let manifest = context.manifest
        let submission = context.submission
        let uiSnapshot = context.uiSnapshot
        let resolvedSteeringScope = submission.steeringScope
            ?? (uiSnapshot.steeringScope.isEmpty ? nil : uiSnapshot.steeringScope)
        return RuntimeTurnOrchestrationInput(
            sessionID: manifest.sessionID,
            userPromptEventID: submission.id,
            prompt: submission.prompt,
            actorTag: submission.actorTag,
            engineeringMode: services.profileStore.engineeringMode,
            rateLimitMode: services.profileStore.apiRateLimitMode,
            localPermissionMode: uiSnapshot.localPermissionMode
                ?? manifest.workspaceSnapshot?.localPermissionMode
                ?? .defaultValue,
            contextGraphMode: services.profileStore.contextGraphMode,
            contextGraph: prepared.contextGraph,
            agentCatalog: prepared.agentCatalog,
            modelCatalog: prepared.modelCatalog,
            harnessCatalog: context.harnessCatalog,
            mcpSnapshots: mcpSnapshots,
            attachments: ingestedAttachments,
            mentions: submission.resolvedMentions,
            contextSupplement: prepared.contextSupplement,
            parsedSlashInvocation: context.parsedSlash,
            activeStickyModesByAgentCode: uiSnapshot.activeStickyMode.map { [submission.actorTag.code: $0] } ?? [:],
            disabledHarnessIDsByAgentCode: uiSnapshot.disabledHarnessIDs.isEmpty
                ? [:]
                : [submission.actorTag.code: uiSnapshot.disabledHarnessIDs],
            projectID: manifest.projectID,
            projectName: prepared.projectName,
            existingChangedFiles: uiSnapshot.changedFiles,
            maxDelegationDepth: prepared.maxDelegationDepth,
            steeringScope: resolvedSteeringScope,
            activeProjectLessons: prepared.activeProjectLessons
        )
    }

    struct RollbackPromptRequest {
        let sessionID: UUID
        let userEventID: UUID
        let actorTag: AgentActorTag
        let revertFileChanges: Bool
    }

    struct GrillAnswersRequest {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let selectedOptionID: String
        let customAnswer: String?
    }

    static func handleRollbackToUserPrompt(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        request: RollbackPromptRequest
    ) async throws -> ChatTimelineSnapshot {
        if let manifest = await coordinator.resolveManifest(using: services, sessionID: request.sessionID) {
            await services.ensureSessionBootstrapped(manifest)
        }
        try await services.kernel.rollbackToUserPrompt(
            sessionID: request.sessionID,
            eventID: request.userEventID,
            actorTag: request.actorTag,
            revertFileChanges: request.revertFileChanges
        )
        if request.revertFileChanges {
            await coordinator.workbench?.orchestration.refreshContextGraph()
        }
        return try await buildTimelineSnapshot(
            services: services,
            coordinator: coordinator,
            sessionID: request.sessionID,
            actorTag: request.actorTag
        )
    }

    static func handleSubmitGrillAnswers(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        request: GrillAnswersRequest
    ) async throws -> ChatTimelineSnapshot {
        let currentMessages = coordinator.workbench?.chatSession.messages ?? []
        if let lastAgentMessage = currentMessages.last(where: { $0.grillQuestionPayload != nil }) {
            try? await services.catalogService.updateSelectedGrillOption(
                sessionID: request.sessionID,
                actorTag: request.actorTag,
                messageID: lastAgentMessage.id,
                selectedOptionID: request.selectedOptionID
            )
        }
        let optionLabel = coordinator.workbench?.chatSession.pendingGrillPayload?.options
            .first(where: { $0.id == request.selectedOptionID })?.title ?? request.selectedOptionID
        let extra = request.customAnswer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let composedReply = extra.isEmpty ? optionLabel : optionLabel + Tokens.grillReplySeparator + extra
        return try await executeLiveTurn(
            services: services,
            coordinator: coordinator,
            sessionID: request.sessionID,
            submission: PromptTurnSubmission(prompt: composedReply, actorTag: request.actorTag)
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
            AutocompleteOffloadInput(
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
        await services.ensureSessionBootstrapped(manifest)

        let prepared = await prepareCompactionOffMainActor(
            CompactionPreparationInput(
                authority: manifest.authority,
                homeDirectoryURL: services.homeDirectoryURL,
                rawPrompt: rawPrompt,
                harnessScanner: services.harnessScanner,
                modelCatalogStore: services.modelCatalogStore,
                slashAndMentionService: services.slashAndMentionService
            )
        )

        let outcome = await services.slashAndMentionService.executeCompaction(
            sessionID: sessionID,
            actorTag: actorTag,
            parsedInvocation: prepared.parsed,
            candidateModels: prepared.candidateModels,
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
}

// ABOUTME: AppComposition/LivePorts+ChatExecution.swift
// ROLE: Фоновые @concurrent загрузчики таймлайна, автодополнения и оценок ходов для LiveChatAndComposerPorts.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Выполняет фоновую подготовку истории чата и автодополнения без задержек основного потока UI.

import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness

extension LiveChatAndComposerPorts {
    struct AutocompleteOffloadInput: Sendable {
        let authority: WorkspaceAuthority?
        let homeDirectoryURL: URL
        let cachedHarness: HarnessCatalogSnapshot?
        let cachedContextGraph: ContextGraphSnapshot?
        let disabledIDs: Set<String>
        let contextGraphMode: AgentContextGraphMode
        let changedFiles: [AgentChangedFileItem]
        let unpushedCommits: [AgentUnpushedCommitItem]
        let sessionArtifacts: [AgentArtifactItem]
        let mcpResources: [MCPDiscoveredResourceDescriptor]
        let harnessScanner: WorkspaceHarnessScanner
        let contextGraphScanner: WorkspaceContextGraphScanner
        let slashAndMentionService: RuntimeSlashAndMentionService
    }

    @concurrent
    static func buildAutocompleteOffMainActor(
        _ input: AutocompleteOffloadInput
    ) async -> (
        slashCommands: [SlashCommandDescriptor],
        atMentions: [AtMentionCandidateDescriptor]
    ) {
        let harnessCatalog = input.cachedHarness ?? input.harnessScanner.scanHarness(
            workspaceAuthority: input.authority,
            homeDirectoryURL: input.homeDirectoryURL
        )
        let slashCommands = input.slashAndMentionService.availableSlashCommands(
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: input.disabledIDs
        )
        let contextGraph = input.cachedContextGraph
            ?? input.contextGraphScanner.scanContextGraph(workspaceAuthority: input.authority)

        let catalogInput = AtMentionCatalogInput(
            workspaceAuthority: input.authority,
            contextGraphMode: input.contextGraphMode,
            contextGraphSnapshot: contextGraph,
            changedFiles: input.changedFiles,
            unpushedCommits: input.unpushedCommits,
            sessionArtifacts: input.sessionArtifacts,
            mcpResources: input.mcpResources,
            squadSpecs: DefaultSystemHarnessProvider.shared.declaredSquadSpecs
        )
        let mentionSnapshot = input.slashAndMentionService.buildAtMentionCatalog(input: catalogInput)
        return (slashCommands, mentionSnapshot.allCandidates)
    }

    @concurrent
    static func loadTimelinePayloadOffMainActor(
        sessionID: UUID,
        actorTag: AgentActorTag,
        catalogService: SessionCatalogService,
        sessionEventStore: JSONLSessionEventStore,
        slashAndMentionService: RuntimeSlashAndMentionService,
        proceedPromptLiterals: Set<String> = []
    ) async throws -> (
        messages: [ConversationMessage],
        events: [AgentSessionEvent],
        stickyMode: SessionStickySlashMode?
    ) {
        let messages = try await catalogService.loadUnifiedGroupConversationHistory(
            sessionID: sessionID
        )
        let events = try await sessionEventStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let stickyMode = slashAndMentionService.recomputeStickyMode(
            from: events,
            proceedPromptLiterals: proceedPromptLiterals
        )
        return (messages, events, stickyMode)
    }

    @concurrent
    static func recordStickyModeChangedOffMainActor(
        sessionEventStore: JSONLSessionEventStore,
        sessionID: UUID,
        mode: SessionStickySlashMode?
    ) async throws {
        let event = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: mode)
        )
        try await sessionEventStore.appendEvent(event)
    }

    @concurrent
    static func recordAgentTurnRatingOffMainActor(
        catalogService: SessionCatalogService,
        sessionID: UUID,
        messageID: UUID,
        actorTag: AgentActorTag,
        rating: AgentTurnTaskRating?
    ) async throws {
        try await catalogService.recordAgentTurnRating(
            sessionID: sessionID,
            messageID: messageID,
            actorTag: actorTag,
            rating: rating
        )
    }

    @concurrent
    static func scanHarnessOffMainActor(
        harnessScanner: WorkspaceHarnessScanner,
        workspaceAuthority: WorkspaceAuthority,
        homeDirectoryURL: URL
    ) async -> HarnessCatalogSnapshot {
        harnessScanner.scanHarness(
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
    }

    struct TurnPreparationOffloadInput: Sendable {
        let sessionID: UUID
        let authority: WorkspaceAuthority
        let projectID: UUID?
        let fallbackProjects: [ProjectResourceConfig]
        let cachedContextGraph: ContextGraphSnapshot?
        let ingestedAttachments: [AgentArtifactItem]
        let agentCatalogStore: AgentCatalogStore
        let modelCatalogStore: ModelCatalogStore
        let sessionEventStore: JSONLSessionEventStore
        let projectConfigStore: ProjectConfigStore
        let contextGraphScanner: WorkspaceContextGraphScanner
        let artifactStore: any SessionArtifactStoring
        let projectLessonStore: ProjectLessonMemoryStore
        let isLearnedGuardrailsInjectionEnabled: Bool
    }

    struct TurnPreparationPayload: Sendable {
        let agentCatalog: AgentCatalogConfiguration
        let modelCatalog: LLMModelCatalogConfiguration
        let contextGraph: ContextGraphSnapshot
        let projectName: String
        let maxDelegationDepth: Int
        let contextSupplement: String
        let activeProjectLessons: [ProjectLessonRecord]
    }

    @concurrent
    static func prepareTurnResourcesOffMainActor(
        _ input: TurnPreparationOffloadInput
    ) async -> TurnPreparationPayload {
        let agentCatalog = (try? input.agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        let baseModelCatalog = (try? input.modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        let sessionManifest = try? await input.sessionEventStore.loadManifest(sessionID: input.sessionID)
        let modelCatalog = baseModelCatalog.applyingSessionOverrides(
            sessionManifest?.workspaceSnapshot?.moduleChainsByAgent
        )
        let contextGraph = input.cachedContextGraph
            ?? input.contextGraphScanner.scanContextGraph(workspaceAuthority: input.authority)
        let project: ProjectResourceConfig? = if let projectID = input.projectID {
            input.fallbackProjects.first(where: { $0.id == projectID })
                ?? (try? input.projectConfigStore.loadProjectConfig(id: projectID))
        } else {
            nil
        }
        let contextSupplement = input.artifactStore.buildPromptContextSupplement(for: input.ingestedAttachments)
        let activeProjectLessons: [ProjectLessonRecord] = if input.isLearnedGuardrailsInjectionEnabled {
            await input.projectLessonStore.loadLessons(
                projectRootURL: input.authority.projectRootDirectoryURL
            ).filter { $0.status == .active }
        } else {
            []
        }
        return TurnPreparationPayload(
            agentCatalog: agentCatalog,
            modelCatalog: modelCatalog,
            contextGraph: contextGraph,
            projectName: project?.name ?? SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
            maxDelegationDepth: project?.maxDelegationDepth ?? AgentToolTokens.defaultMaxDelegationDepth,
            contextSupplement: contextSupplement,
            activeProjectLessons: activeProjectLessons
        )
    }

    struct CompactionPreparationInput: Sendable {
        let authority: WorkspaceAuthority
        let homeDirectoryURL: URL
        let rawPrompt: String
        let harnessScanner: WorkspaceHarnessScanner
        let modelCatalogStore: ModelCatalogStore
        let slashAndMentionService: RuntimeSlashAndMentionService
    }

    @concurrent
    static func prepareCompactionOffMainActor(
        _ input: CompactionPreparationInput
    ) async -> (parsed: ParsedSlashCommandInvocation, candidateModels: [LLMModelDescriptor]) {
        let harnessCatalog = input.harnessScanner.scanHarness(
            workspaceAuthority: input.authority,
            homeDirectoryURL: input.homeDirectoryURL
        )
        let parsed = input.slashAndMentionService.parseSlashInput(
            prompt: input.rawPrompt,
            harnessCatalog: harnessCatalog
        )
        let modelCatalog = (try? input.modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        return (parsed, modelCatalog.models)
    }

    @concurrent
    static func recordInteractiveOutcomeOffMainActor(
        catalogService: SessionCatalogService,
        sessionID: UUID,
        actorTag: AgentActorTag,
        messageID: UUID,
        outcome: ConversationInteractiveOutcome
    ) async throws {
        try await catalogService.recordInteractiveOutcome(
            sessionID: sessionID,
            actorTag: actorTag,
            messageID: messageID,
            outcome: outcome
        )
    }
}

// ABOUTME: AppComposition/LivePorts+ChatExecution.swift
// ROLE: Фоновые @concurrent загрузчики таймлайна, автодополнения и оценок ходов для LiveChatAndComposerPorts.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Выделенное расширение фонового исполнения для удержания размера файлов AppComposition в пределах лимита.

import Domain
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
        let contextGraphScanner: any WorkspaceContextGraphScanning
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
            actorTag: .mainAgent,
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

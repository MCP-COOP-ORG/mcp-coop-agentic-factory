// ABOUTME: AppComposition/LivePorts+ChatExecution.swift
// ROLE: Фоновые @concurrent загрузчики таймлайна, автодополнения и оценок ходов для LiveChatAndComposerPorts.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Выделенное расширение фонового исполнения для удержания размера файлов AppComposition в пределах лимита.

import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness

extension LiveChatAndComposerPorts {
    @concurrent
    // swiftlint:disable:next function_parameter_count
    static func buildAutocompleteOffMainActor(
        authority: WorkspaceAuthority?,
        homeDirectoryURL: URL,
        cachedHarness: HarnessCatalogSnapshot?,
        cachedContextGraph: ContextGraphSnapshot?,
        disabledIDs: Set<String>,
        contextGraphMode: AgentContextGraphMode,
        changedFiles: [AgentChangedFileItem],
        unpushedCommits: [AgentUnpushedCommitItem],
        sessionArtifacts: [AgentArtifactItem],
        mcpResources: [MCPDiscoveredResourceDescriptor],
        harnessScanner: WorkspaceHarnessScanner,
        contextGraphScanner: WorkspaceContextGraphScanner,
        slashAndMentionService: RuntimeSlashAndMentionService
    ) async -> (
        slashCommands: [SlashCommandDescriptor],
        atMentions: [AtMentionCandidateDescriptor]
    ) {
        let harnessCatalog = cachedHarness ?? harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        let slashCommands = slashAndMentionService.availableSlashCommands(
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledIDs
        )
        let contextGraph = cachedContextGraph
            ?? contextGraphScanner.scanContextGraph(workspaceAuthority: authority)

        let catalogInput = AtMentionCatalogInput(
            workspaceAuthority: authority,
            contextGraphMode: contextGraphMode,
            contextGraphSnapshot: contextGraph,
            changedFiles: changedFiles,
            unpushedCommits: unpushedCommits,
            sessionArtifacts: sessionArtifacts,
            mcpResources: mcpResources,
            squadSpecs: DefaultSystemHarnessProvider.shared.declaredSquadSpecs
        )
        let mentionSnapshot = slashAndMentionService.buildAtMentionCatalog(input: catalogInput)
        return (slashCommands, mentionSnapshot.allCandidates)
    }

    @concurrent
    static func loadTimelinePayloadOffMainActor(
        sessionID: UUID,
        actorTag: AgentActorTag,
        catalogService: SessionCatalogService,
        sessionEventStore: JSONLSessionEventStore,
        slashAndMentionService: RuntimeSlashAndMentionService
    ) async throws -> (
        messages: [ConversationMessage],
        events: [AgentSessionEvent],
        stickyMode: SessionStickySlashMode?
    ) {
        let messages = try await catalogService.loadUnifiedGroupConversationHistory(
            sessionID: sessionID
        )
        let events = try await sessionEventStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let stickyMode = slashAndMentionService.recomputeStickyMode(from: messages)
        return (messages, events, stickyMode)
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

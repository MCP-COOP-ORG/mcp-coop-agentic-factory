// ABOUTME: AppComposition/LivePorts+BackgroundExecution.swift
// ROLE: Фоновые @concurrent загрузчики данных вне @MainActor для портов оркестрации, инспектора, таймлайна и автодополнения.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Модуль AppComposition пакета AgenticFactoryKit.

import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness

extension LiveOrchestrationAndInspectorPorts {
    struct OrchestrationOffloadedPayload: Sendable {
        let activeManifest: AgentManifestDescriptor
        let agentCatalog: AgentCatalogConfiguration
        let modelChains: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
        let lifecycleStates: [AgentActorTag: SubagentLifecycleState]
        let workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
        let harnessCatalog: HarnessCatalogSnapshot
        let disabledHarnessIDs: Set<String>
        let contextGraph: ContextGraphSnapshot
        let mcpSnapshots: [String: MCPServerSessionSnapshot]
        let telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    }

    @concurrent
    static func loadOrchestrationPayloadOffMainActor(
        sessionID: UUID?,
        authority: WorkspaceAuthority?,
        selectedAgent: AgentActorTag,
        homeDirectoryURL: URL,
        agentCatalogStore: AgentCatalogStore,
        modelCatalogStore: ModelCatalogStore,
        harnessScanner: WorkspaceHarnessScanner,
        contextGraphScanner: WorkspaceContextGraphScanner,
        turnOrchestrator: RuntimeTurnOrchestrator,
        mcpSessionPool: MCPSessionPool,
        kernel: AgentKernel
    ) async -> OrchestrationOffloadedPayload {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        var agentCatalog = (try? agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        agentCatalog.synchronizeSystemHarnessDefaults()

        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        let modelChains = mapModelChains(
            from: modelCatalog,
            declaredAgents: harnessProvider.declaredSquadAgents
        )

        let harnessCatalog = harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        let mainManifest = agentCatalog.manifest(for: .mainAgent)
            ?? AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let disabledHarnessIDs = Set(mainManifest.disabledHarnessIDs)
        turnOrchestrator.syncSquadHarnessBindings(
            from: harnessCatalog,
            disabledOverridesByAgentCode: [
                AgentActorTag.mainAgent.code: mainManifest.disabledHarnessIDs
            ],
            in: &agentCatalog
        )

        let contextGraph = contextGraphScanner.scanContextGraph(workspaceAuthority: authority)
        let mcpSnapshots = await mcpSessionPool.currentSnapshots()

        var lifecycleStates: [AgentActorTag: SubagentLifecycleState] = [:]
        var workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [:]
        var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]

        if let sessionID {
            let squad = await turnOrchestrator.reconstructSquadState(
                sessionID: sessionID,
                workspaceRootURL: authority?.rootDirectoryURL,
                contextGraph: contextGraph
            )
            lifecycleStates = squad.lifecycleStates
            workingContexts = squad.workingContexts
            telemetryByAgent = squad.telemetryByAgent.isEmpty
                ? await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
                : squad.telemetryByAgent
        }

        let activeManifest = agentCatalog.manifest(for: selectedAgent)
            ?? AgentManifestDescriptor.defaultManifest(for: selectedAgent)

        return OrchestrationOffloadedPayload(
            activeManifest: activeManifest,
            agentCatalog: agentCatalog,
            modelChains: modelChains,
            lifecycleStates: lifecycleStates,
            workingContexts: workingContexts,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            contextGraph: contextGraph,
            mcpSnapshots: mcpSnapshots,
            telemetryByAgent: telemetryByAgent
        )
    }

    @concurrent
    static func scanContextGraphOffMainActor(
        scanner: WorkspaceContextGraphScanner,
        authority: WorkspaceAuthority?
    ) async -> ContextGraphSnapshot {
        scanner.scanContextGraph(workspaceAuthority: authority)
    }

    @concurrent
    static func scanWorkspaceChangesOffMainActor(
        scanner: WorkspaceChangesScanner,
        authority: WorkspaceAuthority
    ) async -> WorkspaceChangesScanResult {
        await scanner.scanChanges(for: authority)
    }

    @concurrent
    static func buildDiffOffMainActor(
        diffProvider: WorkspaceFileDiffProvider,
        fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) async -> AgentFileDiffDocument {
        diffProvider.buildDiffDocument(for: fileItem, authority: authority)
    }

    @concurrent
    static func loadDiagnosticsOffMainActor(
        sessionID: UUID,
        authority: WorkspaceAuthority?,
        catalogService: SessionCatalogService,
        sessionEventStore: JSONLSessionEventStore,
        artifactStore: SessionArtifactStore
    ) async -> (logs: [AgentRuntimeLogRecord], artifacts: [AgentArtifactItem]) {
        let clearedAfter = (try? await sessionEventStore.loadManifest(sessionID: sessionID))?.logsClearedAt
        let logs = (try? await catalogService.loadSessionLogRecords(
            sessionID: sessionID,
            clearedAfter: clearedAfter
        )) ?? []
        let recordedArtifacts = (try? await catalogService.loadSessionArtifacts(sessionID: sessionID)) ?? []
        let scannedArtifacts = artifactStore.scanSessionArtifacts(
            sessionID: sessionID,
            workspaceAuthority: authority
        ).acceptedArtifacts

        var seenKeys: Set<String> = []
        var mergedArtifacts: [AgentArtifactItem] = []
        for item in recordedArtifacts + scannedArtifacts {
            let key = item.artifactFilePath
                ?? (item.kind.rawValue + ShellTokens.artifactDedupeSeparator + item.fileName)
            if seenKeys.insert(key).inserted {
                mergedArtifacts.append(item)
            }
        }
        return (logs, mergedArtifacts)
    }

    @concurrent
    static func checkoutBranchOffMainActor(
        branchName: String,
        authority: WorkspaceAuthority
    ) async -> SafeGitCommandRunner.CommandOutput {
        let runner = SafeGitCommandRunner()
        return runner.checkoutBranch(branchName, in: authority.rootDirectoryURL)
    }

    @concurrent
    static func commitChangesOffMainActor(
        message: String,
        authority: WorkspaceAuthority
    ) async -> SafeGitCommandRunner.CommandOutput {
        let runner = SafeGitCommandRunner()
        return runner.commitAllChanges(message: message, in: authority.rootDirectoryURL)
    }
}

extension LiveChatAndComposerPorts {
    @concurrent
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

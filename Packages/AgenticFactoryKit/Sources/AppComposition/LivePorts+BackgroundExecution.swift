// ABOUTME: AppComposition/LivePorts+BackgroundExecution.swift
// ROLE: Фоновые @concurrent загрузчики и писатели manifest.json вне @MainActor для портов оркестрации, инспектора, таймлайна и автодополнения.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Обеспечивает неблокирующую гидратацию и сохранение раскладки Pipeline, поагентного харнесса, пресетов и Keychain-ключей MCP.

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
        let disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
        let roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
        let contextGraph: ContextGraphSnapshot
        let mcpSnapshots: [String: MCPServerSessionSnapshot]
        let harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot]
        let mcpRibbonSnapshot: SessionTileListSnapshot?
        let mcpConnectorPresets: [MCPConnectorPresetDescriptor]
        let configuredMCPSecretKeysByServerID: [String: Set<String>]
        let telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
        let subagentGridSnapshot: SessionTileListSnapshot?
        let sessionOverriddenSlots: Set<AgentModelModuleKind>
        let roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    }

    @concurrent
    static func loadOrchestrationPayloadOffMainActor(
        sessionID: UUID?,
        authority: WorkspaceAuthority?,
        selectedAgent: AgentActorTag,
        homeDirectoryURL: URL,
        agentCatalogStore: AgentCatalogStore,
        modelCatalogStore: ModelCatalogStore,
        sessionEventStore: JSONLSessionEventStore,
        harnessScanner: WorkspaceHarnessScanner,
        contextGraphScanner: WorkspaceContextGraphScanner,
        turnOrchestrator: RuntimeTurnOrchestrator,
        mcpSessionPool: MCPSessionPool,
        mcpKeychainStore: any MCPKeychainStoring,
        kernel: AgentKernel
    ) async -> OrchestrationOffloadedPayload {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        var agentCatalog = (try? agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        agentCatalog.synchronizeSystemHarnessDefaults()

        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        var modelChains = mapModelChains(
            from: modelCatalog,
            declaredAgents: harnessProvider.declaredSquadAgents
        )
        var sessionOverriddenSlots: Set<AgentModelModuleKind> = []
        var subagentGridSnapshot: SessionTileListSnapshot?
        var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot] = [:]
        var mcpRibbonSnapshot: SessionTileListSnapshot?
        var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:]

        if let sessionID,
           let sessionManifest = try? await sessionEventStore.loadManifest(sessionID: sessionID),
           let workspaceSnapshot = sessionManifest.workspaceSnapshot {
            subagentGridSnapshot = workspaceSnapshot.agentListSnapshot
            mcpRibbonSnapshot = workspaceSnapshot.mcpRibbonSnapshot
            if let rawRibbons = workspaceSnapshot.harnessRibbonSnapshotsByKind {
                for (kindRaw, snap) in rawRibbons {
                    if let kind = HarnessEntityKind(rawValue: kindRaw) {
                        harnessRibbonSnapshotsByKind[kind] = snap
                    }
                }
            }
            if let rawDisabledByAgent = workspaceSnapshot.disabledHarnessIDsByAgent {
                for (code, ids) in rawDisabledByAgent {
                    if let tag = AgentActorTag.parse(code: code) {
                        disabledHarnessIDsByAgent[tag] = Set(ids)
                    }
                }
            }
            if let sessionChains = workspaceSnapshot.moduleChainsByAgent {
                for (agentCode, slotMap) in sessionChains {
                    guard let tag = AgentActorTag.parse(code: agentCode) else { continue }
                    var mappedSlots = modelChains[tag] ?? [:]
                    for (slotRaw, ids) in slotMap {
                        guard let slot = AgentModelModuleKind(rawValue: slotRaw) else { continue }
                        mappedSlots[slot] = ids
                        if tag == .mainAgent {
                            sessionOverriddenSlots.insert(slot)
                        }
                    }
                    modelChains[tag] = mappedSlots
                }
            }
        }

        let roleSpecsByTag = Dictionary(
            uniqueKeysWithValues: harnessProvider.declaredSquadSpecs.map { ($0.actorTag, $0) }
        )

        let harnessCatalog = harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        let roleDefaultDisabledHarnessIDsByAgent = (try? agentCatalogStore.roleDefaultDisabledHarnessIDsByAgent()) ??
            [:]
        let disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: harnessCatalog,
            sessionDisabledByAgent: disabledHarnessIDsByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledHarnessIDsByAgent
        )
        var disabledOverridesByCode: [String: [String]] = [:]
        for (tag, ids) in disabledHarnessIDsByAgent {
            disabledOverridesByCode[tag.code] = ids.sorted()
        }
        if disabledOverridesByCode[AgentActorTag.mainAgent.code] == nil {
            disabledOverridesByCode[AgentActorTag.mainAgent.code] = disabledHarnessIDs.sorted()
        }
        turnOrchestrator.syncSquadHarnessBindings(
            from: harnessCatalog,
            disabledOverridesByAgentCode: disabledOverridesByCode,
            in: &agentCatalog
        )

        let contextGraph = contextGraphScanner.scanContextGraph(workspaceAuthority: authority)
        let mcpSnapshots = await mcpSessionPool.currentSnapshots()
        var configuredMCPSecretKeysByServerID: [String: Set<String>] = [:]
        for snapshot in mcpSnapshots.values where !snapshot.requiredEnvKeys.isEmpty {
            let loaded = mcpKeychainStore.loadConfiguredSecrets(
                for: snapshot.serverID,
                keyNames: snapshot.requiredEnvKeys
            )
            if !loaded.isEmpty {
                configuredMCPSecretKeysByServerID[snapshot.serverID] = Set(loaded.keys)
            }
        }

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
            disabledHarnessIDsByAgent: disabledHarnessIDsByAgent,
            roleDefaultDisabledHarnessIDsByAgent: roleDefaultDisabledHarnessIDsByAgent,
            contextGraph: contextGraph,
            mcpSnapshots: mcpSnapshots,
            harnessRibbonSnapshotsByKind: harnessRibbonSnapshotsByKind,
            mcpRibbonSnapshot: mcpRibbonSnapshot,
            mcpConnectorPresets: MCPConnectorPresetCatalog.allPresets,
            configuredMCPSecretKeysByServerID: configuredMCPSecretKeysByServerID,
            telemetryByAgent: telemetryByAgent,
            subagentGridSnapshot: subagentGridSnapshot,
            sessionOverriddenSlots: sessionOverriddenSlots,
            roleSpecsByTag: roleSpecsByTag
        )
    }

    @concurrent
    static func saveSlotModelChainOffMainActor(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        slot: AgentModelModuleKind,
        modelIDs: [UUID],
        sessionEventStore: JSONLSessionEventStore,
        modelCatalogStore: ModelCatalogStore
    ) async throws {
        if let sessionID,
           var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) {
            var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
            var chains = workspace.moduleChainsByAgent ?? [:]
            var agentChains = chains[actorTag.code] ?? [:]
            agentChains[slot.rawValue] = modelIDs
            chains[actorTag.code] = agentChains
            workspace.moduleChainsByAgent = chains
            manifest.workspaceSnapshot = workspace
            try await sessionEventStore.saveManifest(manifest)
            return
        }

        var catalog = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        var agentChains = catalog.moduleChainsByAgent[actorTag.code] ?? [:]
        agentChains[slot.rawValue] = modelIDs
        catalog.moduleChainsByAgent[actorTag.code] = agentChains
        try modelCatalogStore.saveCatalogConfiguration(catalog)
    }

    @concurrent
    static func resetSlotToGlobalDefaultOffMainActor(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        slot: AgentModelModuleKind,
        sessionEventStore: JSONLSessionEventStore,
        modelCatalogStore: ModelCatalogStore
    ) async throws {
        if let sessionID,
           var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) {
            var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
            var chains = workspace.moduleChainsByAgent ?? [:]
            var agentChains = chains[actorTag.code] ?? [:]
            agentChains.removeValue(forKey: slot.rawValue)
            if agentChains.isEmpty {
                chains.removeValue(forKey: actorTag.code)
            } else {
                chains[actorTag.code] = agentChains
            }
            workspace.moduleChainsByAgent = chains.isEmpty ? nil : chains
            manifest.workspaceSnapshot = workspace
            try await sessionEventStore.saveManifest(manifest)
            return
        }

        var catalog = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        if var agentChains = catalog.moduleChainsByAgent[actorTag.code] {
            agentChains.removeValue(forKey: slot.rawValue)
            if agentChains.isEmpty {
                catalog.moduleChainsByAgent.removeValue(forKey: actorTag.code)
            } else {
                catalog.moduleChainsByAgent[actorTag.code] = agentChains
            }
            try modelCatalogStore.saveCatalogConfiguration(catalog)
        }
    }

    @concurrent
    static func saveSubagentGridSnapshotOffMainActor(
        sessionID: UUID?,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        guard let sessionID,
              var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) else {
            return
        }
        var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
        workspace.agentListSnapshot = snapshot
        manifest.workspaceSnapshot = workspace
        try await sessionEventStore.saveManifest(manifest)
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
        let clearedAfter = await (try? sessionEventStore.loadManifest(sessionID: sessionID))?.logsClearedAt
        let logs = await (try? catalogService.loadSessionLogRecords(
            sessionID: sessionID,
            clearedAfter: clearedAfter
        )) ?? []
        let recordedArtifacts = await (try? catalogService.loadSessionArtifacts(sessionID: sessionID)) ?? []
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

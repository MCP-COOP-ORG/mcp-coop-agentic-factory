// ABOUTME: AppComposition/LivePorts+BackgroundExecution.swift
// ROLE: Фоновые @concurrent загрузчики и писатели manifest.json вне @MainActor для портов оркестрации, инспектора, таймлайна и автодополнения.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Обеспечивает неблокирующую гидратацию и сохранение раскладки Pipeline, поагентного харнесса, пресетов и Keychain-ключей MCP.

import Domain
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

    struct OrchestrationOffloadInput: Sendable {
        let sessionID: UUID?
        let authority: WorkspaceAuthority?
        let selectedAgent: AgentActorTag
        let homeDirectoryURL: URL
        let agentCatalogStore: AgentCatalogStore
        let modelCatalogStore: ModelCatalogStore
        let sessionEventStore: JSONLSessionEventStore
        let harnessScanner: WorkspaceHarnessScanner
        let contextGraphScanner: any WorkspaceContextGraphScanning
        let turnOrchestrator: RuntimeTurnOrchestrator
        let mcpSessionPool: MCPSessionPool
        let mcpKeychainStore: any MCPKeychainStoring
        let kernel: AgentKernel
    }

    @concurrent
    static func loadOrchestrationPayloadOffMainActor(
        _ input: OrchestrationOffloadInput
    ) async -> OrchestrationOffloadedPayload {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        var (agentCatalog, modelChains) = loadBaseCatalogs(
            agentCatalogStore: input.agentCatalogStore,
            modelCatalogStore: input.modelCatalogStore,
            declaredAgents: harnessProvider.declaredSquadAgents
        )
        let sessionOverrides = await loadSessionWorkspaceOverrides(
            sessionID: input.sessionID,
            sessionEventStore: input.sessionEventStore,
            modelChains: &modelChains
        )
        let roleSpecsByTag = Dictionary(
            uniqueKeysWithValues: harnessProvider.declaredSquadSpecs.map { ($0.actorTag, $0) }
        )

        let harnessInput = HarnessContextBuildInput(
            authority: input.authority, homeDirectoryURL: input.homeDirectoryURL,
            agentCatalogStore: input.agentCatalogStore, harnessScanner: input.harnessScanner,
            turnOrchestrator: input.turnOrchestrator,
            disabledHarnessIDsByAgent: sessionOverrides.disabledHarnessIDsByAgent
        )
        let harness = buildOrchestrationHarnessContext(harnessInput, agentCatalog: &agentCatalog)

        let contextGraph = input.contextGraphScanner.scanContextGraph(workspaceAuthority: input.authority)
        let mcpSnapshots = await input.mcpSessionPool.currentSnapshots()
        let configuredMCPSecretKeysByServerID = loadConfiguredMCPSecrets(
            mcpSnapshots: mcpSnapshots,
            mcpKeychainStore: input.mcpKeychainStore
        )
        let squad = await loadSquadTelemetry(
            sessionID: input.sessionID, authority: input.authority, contextGraph: contextGraph,
            turnOrchestrator: input.turnOrchestrator, kernel: input.kernel
        )

        return OrchestrationOffloadedPayload(
            activeManifest: agentCatalog.manifest(for: input.selectedAgent)
                ?? AgentManifestDescriptor.defaultManifest(for: input.selectedAgent),
            agentCatalog: agentCatalog,
            modelChains: modelChains,
            lifecycleStates: squad.lifecycleStates,
            workingContexts: squad.workingContexts,
            harnessCatalog: harness.harnessCatalog,
            disabledHarnessIDs: harness.disabledHarnessIDs,
            disabledHarnessIDsByAgent: sessionOverrides.disabledHarnessIDsByAgent,
            roleDefaultDisabledHarnessIDsByAgent: harness.roleDefaultDisabledHarnessIDsByAgent,
            contextGraph: contextGraph,
            mcpSnapshots: mcpSnapshots,
            harnessRibbonSnapshotsByKind: sessionOverrides.harnessRibbonSnapshotsByKind,
            mcpRibbonSnapshot: sessionOverrides.mcpRibbonSnapshot,
            mcpConnectorPresets: MCPConnectorPresetCatalog.allPresets,
            configuredMCPSecretKeysByServerID: configuredMCPSecretKeysByServerID,
            telemetryByAgent: squad.telemetryByAgent,
            subagentGridSnapshot: sessionOverrides.subagentGridSnapshot,
            sessionOverriddenSlots: sessionOverrides.sessionOverriddenSlots,
            roleSpecsByTag: roleSpecsByTag
        )
    }

    private struct SessionWorkspaceOverrides {
        var sessionOverriddenSlots: Set<AgentModelModuleKind> = []
        var subagentGridSnapshot: SessionTileListSnapshot?
        var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot] = [:]
        var mcpRibbonSnapshot: SessionTileListSnapshot?
        var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:]
    }

    private nonisolated static func loadBaseCatalogs(
        agentCatalogStore: AgentCatalogStore,
        modelCatalogStore: ModelCatalogStore,
        declaredAgents: [AgentActorTag]
    ) -> (AgentCatalogConfiguration, [AgentActorTag: [AgentModelModuleKind: [UUID]]]) {
        var agentCatalog = (try? agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        agentCatalog.synchronizeSystemHarnessDefaults()
        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        let modelChains = mapModelChains(from: modelCatalog, declaredAgents: declaredAgents)
        return (agentCatalog, modelChains)
    }

    private static func loadSessionWorkspaceOverrides(
        sessionID: UUID?,
        sessionEventStore: JSONLSessionEventStore,
        modelChains: inout [AgentActorTag: [AgentModelModuleKind: [UUID]]]
    ) async -> SessionWorkspaceOverrides {
        var overrides = SessionWorkspaceOverrides()
        guard let sessionID,
              let sessionManifest = try? await sessionEventStore.loadManifest(sessionID: sessionID),
              let workspaceSnapshot = sessionManifest.workspaceSnapshot else {
            return overrides
        }
        overrides.subagentGridSnapshot = workspaceSnapshot.agentListSnapshot
        overrides.mcpRibbonSnapshot = workspaceSnapshot.mcpRibbonSnapshot
        if let rawRibbons = workspaceSnapshot.harnessRibbonSnapshotsByKind {
            for (kindRaw, snap) in rawRibbons {
                if let kind = HarnessEntityKind(rawValue: kindRaw) {
                    overrides.harnessRibbonSnapshotsByKind[kind] = snap
                }
            }
        }
        if let rawDisabledByAgent = workspaceSnapshot.disabledHarnessIDsByAgent {
            for (code, ids) in rawDisabledByAgent {
                if let tag = AgentActorTag.parse(code: code) {
                    overrides.disabledHarnessIDsByAgent[tag] = Set(ids)
                }
            }
        }
        if let sessionChains = workspaceSnapshot.moduleChainsByAgent {
            applySessionModelChains(
                sessionChains,
                into: &modelChains,
                overriddenSlots: &overrides.sessionOverriddenSlots
            )
        }
        return overrides
    }

    private static func applySessionModelChains(
        _ sessionChains: [String: [String: [UUID]]],
        into modelChains: inout [AgentActorTag: [AgentModelModuleKind: [UUID]]],
        overriddenSlots: inout Set<AgentModelModuleKind>
    ) {
        for (agentCode, slotMap) in sessionChains {
            guard let tag = AgentActorTag.parse(code: agentCode) else { continue }
            var mappedSlots = modelChains[tag] ?? [:]
            for (slotRaw, ids) in slotMap {
                guard let slot = AgentModelModuleKind(rawValue: slotRaw) else { continue }
                mappedSlots[slot] = ids
                if tag == .mainAgent {
                    overriddenSlots.insert(slot)
                }
            }
            modelChains[tag] = mappedSlots
        }
    }

    private static func loadSquadTelemetry(
        sessionID: UUID?,
        authority: WorkspaceAuthority?,
        contextGraph: ContextGraphSnapshot,
        turnOrchestrator: RuntimeTurnOrchestrator,
        kernel: AgentKernel
    ) async -> (
        lifecycleStates: [AgentActorTag: SubagentLifecycleState],
        workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot],
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) {
        guard let sessionID else { return ([:], [:], [:]) }
        let squad = await turnOrchestrator.reconstructSquadState(
            sessionID: sessionID,
            workspaceRootURL: authority?.rootDirectoryURL,
            contextGraph: contextGraph
        )
        let telemetry = squad.telemetryByAgent.isEmpty
            ? await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
            : squad.telemetryByAgent
        return (squad.lifecycleStates, squad.workingContexts, telemetry)
    }

    private struct HarnessContextBuildInput {
        let authority: WorkspaceAuthority?
        let homeDirectoryURL: URL
        let agentCatalogStore: AgentCatalogStore
        let harnessScanner: WorkspaceHarnessScanner
        let turnOrchestrator: RuntimeTurnOrchestrator
        let disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    }

    private nonisolated static func buildOrchestrationHarnessContext(
        _ input: HarnessContextBuildInput,
        agentCatalog: inout AgentCatalogConfiguration
    ) -> (
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    ) {
        let harnessCatalog = input.harnessScanner.scanHarness(
            workspaceAuthority: input.authority,
            homeDirectoryURL: input.homeDirectoryURL
        )
        let roleDefaults = (try? input.agentCatalogStore.roleDefaultDisabledHarnessIDsByAgent()) ?? [:]
        let disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: harnessCatalog,
            sessionDisabledByAgent: input.disabledHarnessIDsByAgent,
            roleDefaultDisabledByAgent: roleDefaults
        )
        syncAgentHarnessOverrides(
            disabledHarnessIDsByAgent: input.disabledHarnessIDsByAgent,
            disabledHarnessIDs: disabledHarnessIDs,
            harnessCatalog: harnessCatalog,
            turnOrchestrator: input.turnOrchestrator,
            agentCatalog: &agentCatalog
        )
        return (harnessCatalog, disabledHarnessIDs, roleDefaults)
    }

    private nonisolated static func syncAgentHarnessOverrides(
        disabledHarnessIDsByAgent: [AgentActorTag: Set<String>],
        disabledHarnessIDs: Set<String>,
        harnessCatalog: HarnessCatalogSnapshot,
        turnOrchestrator: RuntimeTurnOrchestrator,
        agentCatalog: inout AgentCatalogConfiguration
    ) {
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
    }

    private nonisolated static func loadConfiguredMCPSecrets(
        mcpSnapshots: [String: MCPServerSessionSnapshot],
        mcpKeychainStore: any MCPKeychainStoring
    ) -> [String: Set<String>] {
        var configured: [String: Set<String>] = [:]
        for snapshot in mcpSnapshots.values where !snapshot.requiredEnvKeys.isEmpty {
            let loaded = mcpKeychainStore.loadConfiguredSecrets(
                for: snapshot.serverID,
                keyNames: snapshot.requiredEnvKeys
            )
            if !loaded.isEmpty {
                configured[snapshot.serverID] = Set(loaded.keys)
            }
        }
        return configured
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
        scanner: any WorkspaceContextGraphScanning,
        authority: WorkspaceAuthority?
    ) async -> ContextGraphSnapshot {
        scanner.scanContextGraph(workspaceAuthority: authority)
    }

    @concurrent
    static func scanWorkspaceChangesOffMainActor(
        scanner: any WorkspaceChangesScanning,
        authority: WorkspaceAuthority
    ) async -> WorkspaceChangesScanResult {
        await scanner.scanChanges(for: authority)
    }

    @concurrent
    static func buildDiffOffMainActor(
        diffProvider: any WorkspaceFileDiffProviding,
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
        artifactStore: any SessionArtifactStoring
    ) async -> (logs: [AgentRuntimeLogRecord], artifacts: [AgentArtifactItem]) {
        let clearedAfter = await (try? sessionEventStore.loadManifest(sessionID: sessionID))?.logsClearedAt
        let logs = await (try? catalogService.loadSessionLogRecords(
            sessionID: sessionID,
            clearedAfter: clearedAfter
        )) ?? []
        let recordedArtifacts = await (try? catalogService.loadSessionArtifacts(sessionID: sessionID)) ?? []
        let scannedArtifacts = artifactStore.scanSessionArtifacts(
            sessionID: sessionID,
            workspaceAuthority: authority,
            actorTag: .mainAgent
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

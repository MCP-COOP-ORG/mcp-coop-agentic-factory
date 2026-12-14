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
        let rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot]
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
        let contextGraphScanner: WorkspaceContextGraphScanner
        let turnOrchestrator: RuntimeTurnOrchestrator
        let mcpSessionPool: MCPSessionPool
        let mcpKeychainStore: any MCPKeychainStoring
        let kernel: AgentKernel
        let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
        let rateLimitMode: AgentAPIRateLimitMode
        let workspaceRootPath: String?
        let cachedContextGraph: ContextGraphSnapshot?
    }

    @concurrent
    static func loadOrchestrationPayloadOffMainActor(
        _ input: OrchestrationOffloadInput
    ) async -> OrchestrationOffloadedPayload {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        var (agentCatalog, modelCatalog) = loadBaseCatalogs(
            agentCatalogStore: input.agentCatalogStore,
            modelCatalogStore: input.modelCatalogStore
        )
        var modelChains: [AgentActorTag: [AgentModelModuleKind: [UUID]]] = [:]
        let sessionOverrides = await loadSessionWorkspaceOverrides(
            sessionID: input.sessionID,
            sessionEventStore: input.sessionEventStore,
            modelChains: &modelChains
        )
        let harness = buildOrchestrationHarnessContext(
            HarnessContextBuildInput(
                authority: input.authority, homeDirectoryURL: input.homeDirectoryURL,
                agentCatalogStore: input.agentCatalogStore, harnessScanner: input.harnessScanner,
                turnOrchestrator: input.turnOrchestrator,
                disabledHarnessIDsByAgent: sessionOverrides.disabledHarnessIDsByAgent
            ),
            agentCatalog: &agentCatalog
        )
        let contextGraph = input.cachedContextGraph
            ?? input.contextGraphScanner.scanContextGraph(workspaceAuthority: input.authority)
        let mcpSnapshots = await input.mcpSessionPool.currentSnapshots(forWorkspaceRootPath: input.workspaceRootPath)
        let squad = await loadSquadTelemetry(
            sessionID: input.sessionID, authority: input.authority, contextGraph: contextGraph,
            turnOrchestrator: input.turnOrchestrator, kernel: input.kernel
        )
        return makeOrchestrationOffloadedPayload(
            PayloadAssemblyContext(
                input: input,
                agentCatalog: agentCatalog,
                modelCatalog: modelCatalog,
                modelChains: modelChains,
                sessionOverrides: sessionOverrides,
                harnessCatalog: harness.harnessCatalog,
                disabledHarnessIDs: harness.disabledHarnessIDs,
                roleDefaultDisabledHarnessIDsByAgent: harness.roleDefaultDisabledHarnessIDsByAgent,
                contextGraph: contextGraph,
                mcpSnapshots: mcpSnapshots,
                lifecycleStates: squad.lifecycleStates,
                workingContexts: squad.workingContexts,
                telemetryByAgent: squad.telemetryByAgent,
                roleSpecsByTag: Dictionary(
                    uniqueKeysWithValues: harnessProvider.declaredSquadSpecs.map {
                        (AgentInstanceID(roleSlug: $0.roleSlug), $0)
                    }
                )
            )
        )
    }

    private struct PayloadAssemblyContext {
        let input: OrchestrationOffloadInput
        let agentCatalog: AgentCatalogConfiguration
        let modelCatalog: LLMModelCatalogConfiguration
        let modelChains: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
        let sessionOverrides: SessionWorkspaceOverrides
        let harnessCatalog: HarnessCatalogSnapshot
        let disabledHarnessIDs: Set<String>
        let roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
        let contextGraph: ContextGraphSnapshot
        let mcpSnapshots: [String: MCPServerSessionSnapshot]
        let lifecycleStates: [AgentActorTag: SubagentLifecycleState]
        let workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
        let telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
        let roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    }

    private nonisolated static func makeOrchestrationOffloadedPayload(
        _ ctx: PayloadAssemblyContext
    ) -> OrchestrationOffloadedPayload {
        OrchestrationOffloadedPayload(
            activeManifest: ctx.agentCatalog.manifest(for: ctx.input.selectedAgent)
                ?? AgentManifestDescriptor.defaultManifest(for: ctx.input.selectedAgent),
            agentCatalog: ctx.agentCatalog,
            modelChains: ctx.modelChains,
            lifecycleStates: ctx.lifecycleStates,
            workingContexts: ctx.workingContexts,
            harnessCatalog: ctx.harnessCatalog,
            disabledHarnessIDs: ctx.disabledHarnessIDs,
            disabledHarnessIDsByAgent: ctx.sessionOverrides.disabledHarnessIDsByAgent,
            roleDefaultDisabledHarnessIDsByAgent: ctx.roleDefaultDisabledHarnessIDsByAgent,
            contextGraph: ctx.contextGraph,
            mcpSnapshots: ctx.mcpSnapshots,
            harnessRibbonSnapshotsByKind: ctx.sessionOverrides.harnessRibbonSnapshotsByKind,
            mcpRibbonSnapshot: ctx.sessionOverrides.mcpRibbonSnapshot,
            mcpConnectorPresets: MCPConnectorPresetCatalog.allPresets,
            configuredMCPSecretKeysByServerID: loadConfiguredMCPSecrets(
                mcpSnapshots: ctx.mcpSnapshots,
                mcpKeychainStore: ctx.input.mcpKeychainStore
            ),
            telemetryByAgent: ctx.telemetryByAgent,
            rateLimitsByModelKey: buildInitialRateLimits(
                models: ctx.modelCatalog.models,
                rateLimitCoordinator: ctx.input.rateLimitCoordinator,
                rateLimitMode: ctx.input.rateLimitMode
            ),
            subagentGridSnapshot: ctx.sessionOverrides.subagentGridSnapshot,
            sessionOverriddenSlots: ctx.sessionOverrides.sessionOverriddenSlots,
            roleSpecsByTag: ctx.roleSpecsByTag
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
        modelCatalogStore: ModelCatalogStore
    ) -> (AgentCatalogConfiguration, LLMModelCatalogConfiguration) {
        var agentCatalog = (try? agentCatalogStore.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration()
        agentCatalog.synchronizeSystemHarnessDefaults()
        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()
        return (agentCatalog, modelCatalog)
    }

    private nonisolated static func buildInitialRateLimits(
        models: [LLMModelDescriptor],
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator,
        rateLimitMode: AgentAPIRateLimitMode
    ) -> [String: LLMProviderRateLimitSnapshot] {
        var snapshots: [String: LLMProviderRateLimitSnapshot] = [:]
        for model in models {
            if let snapshot = rateLimitCoordinator.makeLocalQuotaSnapshot(for: model, mode: rateLimitMode) {
                snapshots[snapshot.modelKey] = snapshot
            }
        }
        return snapshots
    }

    @concurrent
    static func resetModelDailyQuotaOffMainActor(
        modelKey: String,
        modelCatalogStore: ModelCatalogStore,
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator,
        rateLimitMode: AgentAPIRateLimitMode,
        eventBus: AgentEventBus
    ) async {
        let normalizedKey = LLMModelCapabilitiesTokens.normalizeModelKey(modelKey)
        guard !normalizedKey.isEmpty else { return }
        rateLimitCoordinator.resetDailyQuota(forModelKey: normalizedKey)
        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        if let matchingModel = modelCatalog.models.first(
            where: { rateLimitCoordinator.modelKey(for: $0) == normalizedKey }
        ), let snapshot = rateLimitCoordinator.makeLocalQuotaSnapshot(for: matchingModel, mode: rateLimitMode) {
            eventBus.publishModelRateLimit(snapshot)
            return
        }
        eventBus.publishModelRateLimit(
            LLMProviderRateLimitSnapshot(
                modelKey: normalizedKey,
                isDailyQuotaExhausted: false,
                source: .localThrottleWindow
            )
        )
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
                if let tag = AgentActorTag.parse(code) {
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
            guard let tag = AgentActorTag.parse(agentCode) else { continue }
            var mappedSlots = modelChains[tag] ?? [:]
            for (slotRaw, ids) in slotMap {
                guard let slot = AgentModelModuleKind(rawValue: slotRaw) else { continue }
                mappedSlots[slot] = ids
                if tag == .defaultRoot {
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
            for: .defaultRoot,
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
        if disabledOverridesByCode[AgentActorTag.defaultRoot.code] == nil {
            disabledOverridesByCode[AgentActorTag.defaultRoot.code] = disabledHarnessIDs.sorted()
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
            actorTag: .defaultRoot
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
        return await runner.checkoutBranchAsync(branchName, in: authority.rootDirectoryURL)
    }

    @concurrent
    static func commitChangesOffMainActor(
        message: String,
        authority: WorkspaceAuthority
    ) async -> SafeGitCommandRunner.CommandOutput {
        let runner = SafeGitCommandRunner()
        return await runner.commitAllChangesAsync(message: message, in: authority.rootDirectoryURL)
    }
}

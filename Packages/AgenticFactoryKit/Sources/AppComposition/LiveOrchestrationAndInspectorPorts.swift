// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts.swift
// ROLE: Боевые адаптеры OrchestrationActionPort, SourceControlActionPort и DiagnosticsActionPort поверх сервисов рантайма и песочницы.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые вызовы UI вне реактивных сторов.
// CONTEXT: Связывает операции пультов Pipeline и Harness Control Deck (поагентный харнесс, Role Defaults, MCP-порты, каскадный Stop) с @concurrent исполнением.

package import PresentationState
import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
import SystemHarness

/// Фабрики боевых адаптеров оркестрации агентов, контроля версий Git и диагностического инспектора.
package enum LiveOrchestrationAndInspectorPorts {
    nonisolated enum ShellTokens {
        static let zshExecutablePath = "/bin/zsh"
        static let commandFlag = "-lc"
        static let artifactDedupeSeparator = ":"
    }

    package static func makeOrchestrationPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> OrchestrationActionPort {
        let openContextNodeInObsidian: @MainActor (String) -> Void = { canonicalFilePath in
            services.workspaceSystem.openInObsidianOrFinder(canonicalFilePath: canonicalFilePath)
        }
        let deleteMCPServer: @MainActor (UUID?, String) async throws -> Void = { sessionID, serverID in
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            try await deleteMCPServerOffMainActor(
                serverID: serverID,
                authority: authority,
                homeDirectoryURL: services.homeDirectoryURL,
                cachedCatalog: coordinator.workbench?.orchestration.harnessCatalog,
                harnessScanner: services.harnessScanner,
                mcpManagementService: services.mcpManagementService
            )
        }
        let connectOrCheckMCP: @MainActor (UUID?, String) async throws
            -> MCPServerSessionSnapshot = { sessionID, serverID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                return try await connectOrCheckMCPServerOffMainActor(
                    serverID: serverID,
                    authority: authority,
                    homeDirectoryURL: services.homeDirectoryURL,
                    cachedCatalog: coordinator.workbench?.orchestration.harnessCatalog,
                    harnessScanner: services.harnessScanner,
                    mcpManagementService: services.mcpManagementService
                )
            }
        return OrchestrationActionPort(
            loadOrchestration: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let selectedAgent = coordinator.workbench?.orchestration.selectedAgentTag ?? .mainAgent
                let payload = await loadOrchestrationPayloadOffMainActor(
                    sessionID: sessionID,
                    authority: authority,
                    selectedAgent: selectedAgent,
                    homeDirectoryURL: services.homeDirectoryURL,
                    agentCatalogStore: services.agentCatalogStore,
                    modelCatalogStore: services.modelCatalogStore,
                    sessionEventStore: services.sessionEventStore,
                    harnessScanner: services.harnessScanner,
                    contextGraphScanner: services.contextGraphScanner,
                    turnOrchestrator: services.turnOrchestrator,
                    mcpSessionPool: services.mcpSessionPool,
                    mcpKeychainStore: services.mcpKeychainStore,
                    kernel: services.kernel
                )

                return OrchestrationSnapshot(
                    activeAgentManifest: payload.activeManifest,
                    agentCatalog: payload.agentCatalog,
                    modelChainsByAgent: payload.modelChains,
                    subagentLifecycleStates: payload.lifecycleStates,
                    subagentWorkingContexts: payload.workingContexts,
                    harnessCatalog: payload.harnessCatalog,
                    disabledHarnessIDs: payload.disabledHarnessIDs,
                    disabledHarnessIDsByAgent: payload.disabledHarnessIDsByAgent,
                    roleDefaultDisabledHarnessIDsByAgent: payload.roleDefaultDisabledHarnessIDsByAgent,
                    contextGraph: payload.contextGraph,
                    mcpSnapshotsByServerID: payload.mcpSnapshots,
                    harnessRibbonSnapshotsByKind: payload.harnessRibbonSnapshotsByKind,
                    mcpRibbonSnapshot: payload.mcpRibbonSnapshot,
                    mcpConnectorPresets: payload.mcpConnectorPresets,
                    configuredMCPSecretKeysByServerID: payload.configuredMCPSecretKeysByServerID,
                    sessionTelemetry: payload.telemetryByAgent[selectedAgent],
                    telemetryByAgent: payload.telemetryByAgent,
                    subagentGridSnapshot: payload.subagentGridSnapshot,
                    sessionOverriddenSlots: payload.sessionOverriddenSlots,
                    roleSpecsByTag: payload.roleSpecsByTag
                )
            },
            assignModelToSlot: { _, actorTag, slot, modelID in
                var catalog = (try? services.modelCatalogStore.loadCatalogConfiguration())
                    ?? LLMModelCatalogConfiguration()
                var agentChains = catalog.moduleChainsByAgent[actorTag.code] ?? [:]
                var chain = agentChains[slot.rawValue] ?? []
                if !chain.contains(modelID) {
                    chain.append(modelID)
                }
                agentChains[slot.rawValue] = chain
                catalog.moduleChainsByAgent[actorTag.code] = agentChains
                try services.modelCatalogStore.saveCatalogConfiguration(catalog)
            },
            removeModelFromSlot: { _, actorTag, slot, modelID in
                var catalog = (try? services.modelCatalogStore.loadCatalogConfiguration())
                    ?? LLMModelCatalogConfiguration()
                guard var agentChains = catalog.moduleChainsByAgent[actorTag.code],
                      var chain = agentChains[slot.rawValue] else {
                    return
                }
                chain.removeAll { $0 == modelID }
                agentChains[slot.rawValue] = chain.isEmpty ? nil : chain
                catalog.moduleChainsByAgent[actorTag.code] = agentChains
                try services.modelCatalogStore.saveCatalogConfiguration(catalog)
            },
            setHarnessEntityEnabled: { sessionID, actorTag, entityID, isEnabled in
                let cachedCatalog = coordinator.workbench?.orchestration.harnessCatalog
                try await setHarnessEntityEnabledOffMainActor(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    entityID: entityID,
                    isEnabled: isEnabled,
                    harnessCatalog: cachedCatalog,
                    agentCatalogStore: services.agentCatalogStore,
                    sessionEventStore: services.sessionEventStore
                )
            },
            refreshContextGraph: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let scanner = services.contextGraphScanner
                return await scanContextGraphOffMainActor(scanner: scanner, authority: authority)
            },
            syncMCPServers: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let outcome = await services.mcpManagementService.synchronizeServersAndRoots(
                    workspaceAuthority: authority
                )
                return outcome.snapshotsByServerID
            },
            saveMCPServer: { sessionID, draft in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let outcome = try await services.mcpManagementService.saveServerConfiguration(
                    draft,
                    workspaceAuthority: authority
                )
                if let reconnected = outcome.reconnectedSnapshot
                    ?? outcome.snapshotsByServerID[draft.serverKey]
                    ?? outcome.snapshotsByServerID.values.first(where: { $0.serverTitle == draft.serverKey }) {
                    return reconnected
                }
                throw LiveCompositionError.mcpServerSnapshotMissing(draft.serverKey)
            },
            deleteMCPServer: deleteMCPServer,
            saveMCPSecret: { serverID, envKey, secretValue in
                try await saveMCPSecretOffMainActor(
                    serverID: serverID,
                    envKey: envKey,
                    secretValue: secretValue,
                    keychainStore: services.mcpKeychainStore
                )
            },
            setSubagentOverride: { sessionID, actorTag, targetState in
                guard let sessionID else { return }
                if let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) {
                    await services.activateSessionInKernel(manifest)
                }
                switch targetState {
                case .stopped:
                    await services.turnOrchestrator.stopAgent(sessionID: sessionID, actorTag: actorTag)
                case .sleeping:
                    _ = await services.turnOrchestrator.putSubagentToSleep(sessionID: sessionID, actorTag: actorTag)
                case .working, .standby:
                    _ = try await services.kernel.recordSubagentLifecycleTransition(
                        actorTag: actorTag,
                        state: targetState
                    )
                }
            },
            setSlotModelChain: { sessionID, actorTag, slot, modelIDs in
                try await saveSlotModelChainOffMainActor(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    slot: slot,
                    modelIDs: modelIDs,
                    sessionEventStore: services.sessionEventStore,
                    modelCatalogStore: services.modelCatalogStore
                )
            },
            resetSlotToGlobalDefault: { sessionID, actorTag, slot in
                try await resetSlotToGlobalDefaultOffMainActor(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    slot: slot,
                    sessionEventStore: services.sessionEventStore,
                    modelCatalogStore: services.modelCatalogStore
                )
            },
            saveSubagentGridSnapshot: { sessionID, snapshot in
                try await saveSubagentGridSnapshotOffMainActor(
                    sessionID: sessionID,
                    snapshot: snapshot,
                    sessionEventStore: services.sessionEventStore
                )
            },
            stopMainAgentCascade: { sessionID in
                guard let sessionID else { return }
                await services.turnOrchestrator.stopAgent(sessionID: sessionID, actorTag: .mainAgent)
            },
            openContextNodeInObsidian: openContextNodeInObsidian,
            saveAgentHarnessRoleDefaults: { actorTag, disabledIDs in
                try await saveAgentHarnessRoleDefaultsOffMainActor(
                    actorTag: actorTag,
                    disabledIDs: disabledIDs,
                    agentCatalogStore: services.agentCatalogStore
                )
            },
            resetAgentHarnessToRoleDefaults: { sessionID, actorTag in
                try await resetAgentHarnessToRoleDefaultsOffMainActor(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    sessionEventStore: services.sessionEventStore
                )
            },
            saveMCPRibbonSnapshot: { sessionID, snapshot in
                try await saveMCPRibbonSnapshotOffMainActor(
                    sessionID: sessionID,
                    snapshot: snapshot,
                    sessionEventStore: services.sessionEventStore
                )
            },
            saveHarnessRibbonSnapshot: { sessionID, kind, snapshot in
                try await saveHarnessRibbonSnapshotOffMainActor(
                    sessionID: sessionID,
                    kind: kind,
                    snapshot: snapshot,
                    sessionEventStore: services.sessionEventStore
                )
            },
            checkMCPServerHealth: connectOrCheckMCP,
            authenticateMCPServerOAuth: connectOrCheckMCP,
            deleteMCPSecret: { serverID, envKey in
                try await deleteMCPSecretOffMainActor(
                    serverID: serverID,
                    envKey: envKey,
                    keychainStore: services.mcpKeychainStore
                )
            },
            openHarnessFile: { canonicalFilePath in
                services.workspaceSystem.openHarnessFile(canonicalFilePath: canonicalFilePath)
            }
        )
    }

    package static func makeSourceControlPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> SourceControlActionPort {
        SourceControlActionPort(
            scanChanges: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            loadFileDiff: { sessionID, fileItem in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let diffProvider = services.diffProvider
                return await buildDiffOffMainActor(
                    diffProvider: diffProvider,
                    fileItem: fileItem,
                    authority: authority
                )
            },
            revertFile: { sessionID, fileItem in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                _ = await services.sandboxPolicyService.revertChangedFile(
                    fileItem,
                    authority: authority,
                    kernel: services.kernel
                )
                await coordinator.workbench?.orchestration.refreshContextGraph()
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            revertAllChanges: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let currentFiles: [AgentChangedFileItem] = if let cached = coordinator.workbench?.sourceControl
                    .changedFiles, !cached.isEmpty {
                    cached
                } else {
                    await (services.changesScanner.scanChanges(for: authority)).changedFiles
                }
                _ = await services.sandboxPolicyService.revertAllChangedFiles(
                    currentFiles,
                    authority: authority,
                    kernel: services.kernel
                )
                await coordinator.workbench?.orchestration.refreshContextGraph()
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            switchIsolationMode: { sessionID, mode in
                guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
                    throw LiveCompositionError.sessionNotFound(sessionID)
                }
                await services.activateSessionInKernel(manifest)
                let updatedAuthority = try await services.kernel.setSessionIsolationMode(mode)
                if let refreshed = try? await services.sessionEventStore.loadManifest(sessionID: sessionID) {
                    coordinator.workbench?.projects.upsertSessionManifest(refreshed)
                }
                return await buildSourceControlSnapshot(services: services, authority: updatedAuthority)
            },
            switchBranch: { sessionID, branchName in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let output = await checkoutBranchOffMainActor(branchName: branchName, authority: authority)
                if !output.isSuccess {
                    throw LiveCompositionError.gitOperationFailed(output.stderrUTF8)
                }
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            commitChanges: { sessionID, message in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let output = await commitChangesOffMainActor(message: message, authority: authority)
                if !output.isSuccess {
                    throw LiveCompositionError.gitOperationFailed(output.stderrUTF8)
                }
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            pushCurrentBranch: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                _ = await services.sandboxPolicyService.pushUnpushedCommits(
                    authority: authority,
                    kernel: services.kernel
                )
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            runShadowDryRun: { sessionID, commandLine in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let commandSpec = SandboxCommandSpec(
                    executablePath: ShellTokens.zshExecutablePath,
                    arguments: [ShellTokens.commandFlag, commandLine],
                    workingDirectoryURL: authority.rootDirectoryURL
                )
                let proxyEndpoint = await services.sandboxPolicyService.ensureEgressProxyEndpoint()
                let outcome = try await services.shadowDryRunService.executeDryRun(
                    command: commandSpec,
                    commandLine: commandLine,
                    authority: authority,
                    sandboxExecutor: services.sandboxRunner,
                    egressProxyEndpoint: proxyEndpoint,
                    forceManualReview: true
                )
                services.stagedShadowDeltasByID[outcome.delta.id] = outcome.delta
                return outcome
            },
            applyShadowDryRun: { sessionID, deltaID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator)
                else {
                    throw LiveCompositionError.shadowDeltaNotFound(deltaID)
                }
                _ = await services.sandboxPolicyService.applyShadowDelta(
                    delta,
                    authority: authority,
                    kernel: services.kernel
                )
                services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            discardShadowDryRun: { _, deltaID in
                guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator)
                else {
                    return
                }
                services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
                await services.sandboxPolicyService.discardShadowDelta(delta, kernel: services.kernel)
            }
        )
    }

    package static func makeDiagnosticsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> DiagnosticsActionPort {
        DiagnosticsActionPort(
            loadDiagnostics: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let catalogService = services.catalogService
                let sessionEventStore = services.sessionEventStore
                let artifactStore = services.artifactStore
                let loaded = await loadDiagnosticsOffMainActor(
                    sessionID: sessionID,
                    authority: authority,
                    catalogService: catalogService,
                    sessionEventStore: sessionEventStore,
                    artifactStore: artifactStore
                )
                return DiagnosticsSnapshot(
                    logs: loaded.logs,
                    artifacts: loaded.artifacts,
                    browserHostFacts: services.browserSessionRegistry.hostFacts(for: sessionID)
                )
            },
            clearLogs: { sessionID in
                let clearedAt = Date()
                _ = try await services.kernel.updateSessionManifest(sessionID: sessionID) { manifest in
                    manifest.logsClearedAt = clearedAt
                }
            },
            revealArtifactInFinder: { _, artifact in
                guard let path = artifact.artifactFilePath, !path.isEmpty else { return }
                services.workspaceSystem.revealInFinder(url: URL(fileURLWithPath: path))
            },
            deleteArtifact: { sessionID, artifact in
                guard let sessionID else { return }
                if services.activeKernelSessionID == sessionID {
                    _ = try? await services.kernel.removeAttachedArtifact(
                        fileName: artifact.fileName,
                        kind: artifact.kind,
                        actorTag: artifact.actorTag
                    )
                } else {
                    _ = services.artifactStore.removeArtifact(
                        fileName: artifact.fileName,
                        kind: artifact.kind,
                        sessionID: sessionID
                    )
                }
            },
            setBrowserInteractiveTakeover: { sessionID, isActive in
                services.browserSessionRegistry.session(for: sessionID)?.setInteractiveTakeoverEnabled(isActive)
                return services.browserSessionRegistry.hostFacts(for: sessionID)
            },
            closeBrowserSession: { sessionID in
                await services.sandboxPolicyService.cleanupBrowserSession(sessionID)
            }
        )
    }

    // MARK: - Вспомогательные функции маппинга

    nonisolated static func mapModelChains(
        from catalog: LLMModelCatalogConfiguration,
        declaredAgents: [AgentActorTag]
    ) -> [AgentActorTag: [AgentModelModuleKind: [UUID]]] {
        var result: [AgentActorTag: [AgentModelModuleKind: [UUID]]] = [:]
        for agent in declaredAgents {
            guard let rawSlots = catalog.moduleChainsByAgent[agent.code] else { continue }
            var typedSlots: [AgentModelModuleKind: [UUID]] = [:]
            for slot in AgentModelModuleKind.allCases {
                if let ids = rawSlots[slot.rawValue], !ids.isEmpty {
                    typedSlots[slot] = ids
                }
            }
            if !typedSlots.isEmpty {
                result[agent] = typedSlots
            }
        }
        return result
    }

    private static func upsertAgentManifest(
        _ manifest: AgentManifestDescriptor,
        in catalog: inout AgentCatalogConfiguration
    ) {
        if let index = catalog.agents.firstIndex(where: { $0.actorTag == manifest.actorTag }) {
            catalog.agents[index] = manifest
        } else {
            catalog.agents.append(manifest)
        }
    }

    private static func resolveStagedDelta(
        deltaID: UUID,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ShadowExecutionDelta? {
        if let staged = services.stagedShadowDeltasByID[deltaID] {
            return staged
        }
        if let activeOutcome = coordinator.workbench?.sourceControl.shadowDryRunOutcome,
           activeOutcome.delta.id == deltaID {
            return activeOutcome.delta
        }
        return nil
    }

    private static func buildSourceControlSnapshot(
        services: RuntimeServiceGraph,
        authority: WorkspaceAuthority
    ) async -> SourceControlSnapshot {
        let changesScanner = services.changesScanner
        let scan = await scanWorkspaceChangesOffMainActor(scanner: changesScanner, authority: authority)
        return SourceControlSnapshot(
            changedFiles: scan.changedFiles,
            unpushedCommits: scan.unpushedCommits,
            branchName: scan.detectedBranchName,
            availableBranches: scan.availableBranches,
            isolationMode: authority.checkoutContext?.isolationMode ?? .directCheckout,
            isGitRepository: scan.isGitRepository
        )
    }
}

// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts.swift
// ROLE: Боевые адаптеры OrchestrationActionPort, SourceControlActionPort и DiagnosticsActionPort поверх сервисов Фаз 1–2.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые вызовы UI вне реактивных сторов.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
package import PresentationState
import SystemHarness

/// Фабрики боевых адаптеров оркестрации агентов, контроля версий Git и диагностического инспектора.
package enum LiveOrchestrationAndInspectorPorts {
    private enum ShellTokens {
        static let zshExecutablePath = "/bin/zsh"
        static let commandFlag = "-lc"
        static let artifactDedupeSeparator = ":"
    }

    package static func makeOrchestrationPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> OrchestrationActionPort {
        OrchestrationActionPort(
            loadOrchestration: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let harnessProvider = DefaultSystemHarnessProvider.shared
                var agentCatalog = (try? services.agentCatalogStore.loadCatalogConfiguration())
                    ?? .defaultSquadConfiguration()
                agentCatalog.synchronizeSystemHarnessDefaults()

                let modelCatalog = (try? services.modelCatalogStore.loadCatalogConfiguration())
                    ?? LLMModelCatalogConfiguration()
                let modelChains = mapModelChains(
                    from: modelCatalog,
                    declaredAgents: harnessProvider.declaredSquadAgents
                )

                let harnessCatalog = services.harnessScanner.scanHarness(
                    workspaceAuthority: authority,
                    homeDirectoryURL: services.homeDirectoryURL
                )
                let mainManifest = agentCatalog.manifest(for: .mainAgent)
                    ?? AgentManifestDescriptor.defaultManifest(for: .mainAgent)
                let disabledHarnessIDs = Set(mainManifest.disabledHarnessIDs)
                services.turnOrchestrator.syncSquadHarnessBindings(
                    from: harnessCatalog,
                    disabledOverridesByAgentCode: [
                        AgentActorTag.mainAgent.code: mainManifest.disabledHarnessIDs
                    ],
                    in: &agentCatalog
                )

                let contextGraph = services.contextGraphScanner.scanContextGraph(workspaceAuthority: authority)
                let mcpSnapshots = await services.mcpSessionPool.currentSnapshots()

                var lifecycleStates: [AgentActorTag: SubagentLifecycleState] = [:]
                var workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [:]
                var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]

                if let sessionID {
                    let squad = await services.turnOrchestrator.reconstructSquadState(
                        sessionID: sessionID,
                        workspaceRootURL: authority?.rootDirectoryURL,
                        contextGraph: contextGraph
                    )
                    lifecycleStates = squad.lifecycleStates
                    workingContexts = squad.workingContexts
                    telemetryByAgent = squad.telemetryByAgent.isEmpty
                        ? await services.kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
                        : squad.telemetryByAgent
                }

                let selectedAgent = coordinator.workbench?.orchestration.selectedAgentTag ?? .mainAgent
                let activeManifest = agentCatalog.manifest(for: selectedAgent)
                    ?? AgentManifestDescriptor.defaultManifest(for: selectedAgent)

                return OrchestrationSnapshot(
                    activeAgentManifest: activeManifest,
                    agentCatalog: agentCatalog,
                    modelChainsByAgent: modelChains,
                    subagentLifecycleStates: lifecycleStates,
                    subagentWorkingContexts: workingContexts,
                    harnessCatalog: harnessCatalog,
                    disabledHarnessIDs: disabledHarnessIDs,
                    contextGraph: contextGraph,
                    mcpSnapshotsByServerID: mcpSnapshots,
                    sessionTelemetry: telemetryByAgent[selectedAgent],
                    telemetryByAgent: telemetryByAgent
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
            setHarnessEntityEnabled: { _, entityID, isEnabled in
                var catalog = (try? services.agentCatalogStore.loadCatalogConfiguration())
                    ?? .defaultSquadConfiguration()
                catalog.synchronizeSystemHarnessDefaults()
                var manifest = catalog.manifest(for: .mainAgent)
                    ?? AgentManifestDescriptor.defaultManifest(for: .mainAgent)
                var disabled = Set(manifest.disabledHarnessIDs)
                if isEnabled {
                    disabled.remove(entityID)
                } else {
                    disabled.insert(entityID)
                }
                manifest.disabledHarnessIDs = disabled.sorted()
                upsertAgentManifest(manifest, in: &catalog)
                try services.agentCatalogStore.saveCatalogConfiguration(catalog)
            },
            refreshContextGraph: { sessionID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                return services.contextGraphScanner.scanContextGraph(workspaceAuthority: authority)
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
            deleteMCPServer: { sessionID, serverID in
                let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
                let scanned = coordinator.workbench?.orchestration.harnessCatalog
                    ?? services.harnessScanner.scanHarness(
                        workspaceAuthority: authority,
                        homeDirectoryURL: services.homeDirectoryURL
                    )
                if let entity = scanned.items.first(where: {
                    $0.kind == .mcpServer && ($0.id == serverID || $0.title == serverID)
                }) {
                    _ = try await services.mcpManagementService.deleteServerConfiguration(
                        entity,
                        workspaceAuthority: authority
                    )
                } else {
                    _ = await services.mcpManagementService.disconnectServer(serverID: serverID)
                }
            },
            saveMCPSecret: { serverID, envKey, secretValue in
                try services.mcpKeychainStore.saveServerSecret(secretValue, serverID: serverID, keyName: envKey)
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
                    _ = try await services.kernel.recordSubagentLifecycleTransition(actorTag: actorTag, state: targetState)
                }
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
                return services.diffProvider.buildDiffDocument(for: fileItem, authority: authority)
            },
            revertFile: { sessionID, fileItem in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                _ = await services.sandboxPolicyService.revertChangedFile(
                    fileItem,
                    authority: authority,
                    kernel: services.kernel
                )
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            revertAllChanges: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                let currentFiles: [AgentChangedFileItem]
                if let cached = coordinator.workbench?.sourceControl.changedFiles, !cached.isEmpty {
                    currentFiles = cached
                } else {
                    currentFiles = (await services.changesScanner.scanChanges(for: authority)).changedFiles
                }
                _ = await services.sandboxPolicyService.revertAllChangedFiles(
                    currentFiles,
                    authority: authority,
                    kernel: services.kernel
                )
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
            pushCurrentBranch: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                _ = await services.sandboxPolicyService.pushUnpushedCommits(authority: authority, kernel: services.kernel)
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
                guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator) else {
                    throw LiveCompositionError.shadowDeltaNotFound(deltaID)
                }
                _ = await services.sandboxPolicyService.applyShadowDelta(delta, authority: authority, kernel: services.kernel)
                services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            discardShadowDryRun: { _, deltaID in
                guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator) else {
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
                let logs = (try? await services.catalogService.loadSessionLogRecords(sessionID: sessionID)) ?? []
                let recordedArtifacts = (try? await services.catalogService.loadSessionArtifacts(sessionID: sessionID)) ?? []
                let scannedArtifacts = services.artifactStore.scanSessionArtifacts(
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
                return DiagnosticsSnapshot(
                    logs: logs,
                    artifacts: mergedArtifacts,
                    browserHostFacts: services.browserSessionRegistry.hostFacts(for: sessionID)
                )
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

    private static func mapModelChains(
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
        let scan = await services.changesScanner.scanChanges(for: authority)
        return SourceControlSnapshot(
            changedFiles: scan.changedFiles,
            unpushedCommits: scan.unpushedCommits,
            branchName: scan.detectedBranchName,
            isolationMode: authority.checkoutContext?.isolationMode ?? .directCheckout,
            isGitRepository: scan.isGitRepository
        )
    }
}

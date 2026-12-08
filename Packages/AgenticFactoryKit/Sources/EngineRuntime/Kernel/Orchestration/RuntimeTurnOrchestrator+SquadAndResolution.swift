// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator+SquadAndResolution.swift
// ROLE: Управление жизненным циклом отряда субагентов, сборка сервисов хода и резолв конфигураций моделей/Харнеса.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI, AppStrings и UI-колбэки вида onXDidChange.
// CONTEXT: Вынесенное расширение RuntimeTurnOrchestrator для декомпозиции оркестратора в рамках лимита размера файла.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

package extension RuntimeTurnOrchestrator {
    /// Гранулярно или каскадно останавливает выбранного агента в рамках сессии.
    func stopAgent(sessionID: UUID, actorTag: AgentActorTag) async {
        let activeBeforeCancel = cancellationRegistry.activeAgents(in: sessionID)
        let wasRegistered = activeBeforeCancel.contains(actorTag)
        cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)

        if actorTag.isDefaultRoot {
            for subagent in systemHarnessProvider.declaredSquadAgents where !subagent.isDefaultRoot {
                let isWorking = subagentContextTracker
                    .lifecycleState(sessionID: sessionID, actorTag: subagent) == .working
                if isWorking, !activeBeforeCancel.contains(subagent) {
                    await markSubagentStopped(sessionID: sessionID, actorTag: subagent)
                }
            }
            return
        }

        if !actorTag.isDefaultRoot, !wasRegistered,
           subagentContextTracker.lifecycleState(sessionID: sessionID, actorTag: actorTag) == .working {
            await markSubagentStopped(sessionID: sessionID, actorTag: actorTag)
        }
    }

    /// Переводит резидентного саб-агента в состояние `Sleep`, инвалидируя его 5-контурные кэши и рабочее окно
    /// контекста.
    func putSubagentToSleep(sessionID: UUID, actorTag: AgentActorTag) async -> RuntimeSubagentSquadSnapshot {
        if !actorTag.isDefaultRoot {
            if cancellationRegistry.activeAgents(in: sessionID).contains(actorTag) {
                cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)
            }
            await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: actorTag)
            subagentContextTracker.resetSubagentToSleep(sessionID: sessionID, actorTag: actorTag)
            _ = try? await kernel.recordSubagentLifecycleTransition(
                sessionID: sessionID,
                actorTag: actorTag,
                state: .sleeping,
                resetMemory: true
            )
        }
        let telemetry = await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
        return currentSquadSnapshot(sessionID: sessionID, telemetryByAgent: telemetry)
    }

    /// Реконструирует состояния отряда саб-агентов из `JSONL`-журналов сессии и возвращает консолидированный снимок.
    func reconstructSquadState(
        sessionID: UUID,
        workspaceRootURL: URL?,
        contextGraph: ContextGraphSnapshot = .empty
    ) async -> RuntimeSubagentSquadSnapshot {
        let declaredAgents = systemHarnessProvider.declaredSquadAgents
        var eventsBySubagent: [AgentActorTag: [AgentSessionEvent]] = [:]
        for agent in declaredAgents where !agent.isDefaultRoot {
            eventsBySubagent[agent] = await (try? kernel.catalogService.sessionStore.loadEvents(
                sessionID: sessionID,
                actorTag: agent
            )) ?? []
        }
        let telemetry = await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID, agents: declaredAgents)
        let activeAgents = await kernel.activeExecutingAgents(for: sessionID)
        subagentContextTracker.reconstructSession(
            sessionID: sessionID,
            declaredAgents: declaredAgents,
            eventsByAgent: eventsBySubagent,
            telemetryByAgent: telemetry,
            activeExecutingAgents: activeAgents,
            workspaceRootURL: workspaceRootURL,
            contextGraph: contextGraph
        )
        return currentSquadSnapshot(sessionID: sessionID, telemetryByAgent: telemetry)
    }

    /// Синхронизирует ролевые привязки Харнеса (`Rules / Skills / Hooks / MCP`) для всего отряда с учётом
    /// `mcpAccessPolicy`.
    func syncSquadHarnessBindings(
        from scannedCatalog: HarnessCatalogSnapshot,
        disabledOverridesByAgentCode: [String: [String]] = [:],
        in catalog: inout AgentCatalogConfiguration
    ) {
        for spec in systemHarnessProvider.declaredSquadSpecs {
            let agentID = AgentInstanceID(roleSlug: spec.roleSlug)
            if catalog.manifest(for: agentID) == nil {
                catalog.upsertAgent(AgentManifestDescriptor.defaultManifest(
                    for: agentID,
                    using: systemHarnessProvider,
                    updatedAt: Date()
                ))
            }
        }
        for spec in systemHarnessProvider.declaredSquadSpecs {
            let agentID = AgentInstanceID(roleSlug: spec.roleSlug)
            let disabledIDs = Self.resolveDisabledHarnessIDs(
                for: agentID,
                explicitOverrides: disabledOverridesByAgentCode,
                in: catalog
            )
            catalog.applyHarnessBindings(from: scannedCatalog, disabledHarnessIDs: disabledIDs, for: agentID)
            if !spec.mcpAccessPolicy.allowsMCPAccess {
                var updated = Self.resolveManifest(for: agentID, in: catalog, using: systemHarnessProvider)
                if !updated.boundMCPServers.isEmpty {
                    updated.boundMCPServers = []
                    catalog.upsertAgent(updated)
                }
            }
        }
    }

    static func resolveManifest(
        for actorTag: AgentActorTag,
        in catalog: AgentCatalogConfiguration,
        using provider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        catalog.manifest(for: actorTag)
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: provider, updatedAt: Date())
    }

    static func resolveDecisionChain(
        for actorTag: AgentActorTag,
        in modelCatalog: LLMModelCatalogConfiguration
    ) -> [LLMModelDescriptor] {
        let direct = modelCatalog.resolvedActiveChain(for: actorTag, module: .decision)
        return (!direct.isEmpty || actorTag.isDefaultRoot) ? direct : modelCatalog.resolvedActiveChain(
            for: .defaultRoot,
            module: .decision
        )
    }

    static func resolveExecutionChain(
        for actorTag: AgentActorTag,
        engineeringMode: AgentEngineeringMode,
        thinkingChain: [LLMModelDescriptor],
        in modelCatalog: LLMModelCatalogConfiguration
    ) -> [LLMModelDescriptor] {
        let customExecIDs = modelCatalog.customConfiguredModelIDs(for: actorTag, module: .execution) ?? []
        let hasDedicated = !customExecIDs.isEmpty || modelCatalog.hasProfileModels(for: .execution)
        return switch engineeringMode {
        case .loop: hasDedicated ? modelCatalog.resolvedActiveChain(for: actorTag, module: .execution) : thinkingChain
        case .graph: modelCatalog.resolvedActiveChain(for: actorTag, module: .execution)
        }
    }

    static func resolveDisabledHarnessIDs(
        for actorTag: AgentActorTag,
        explicitOverrides: [String: [String]] = [:],
        in catalog: AgentCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot? = nil
    ) -> Set<String> {
        var sessionDisabledByAgent: [AgentActorTag: Set<String>] = [:]
        for (code, ids) in explicitOverrides {
            if let tag = AgentInstanceID.parse(code) {
                sessionDisabledByAgent[tag] = Set(ids)
            }
        }
        var roleDefaultDisabledByAgent: [AgentActorTag: Set<String>] = [:]
        for manifest in catalog.agents {
            if manifest.actorTag.isDefaultRoot || manifest.hasCustomHarnessDefaults {
                roleDefaultDisabledByAgent[manifest.actorTag] = Set(manifest.disabledHarnessIDs)
            }
        }
        return HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: actorTag,
            catalog: harnessCatalog,
            sessionDisabledByAgent: sessionDisabledByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledByAgent
        )
    }

    static func resolveSubagentExecutionChain(
        for targetAgent: AgentActorTag,
        in modelCatalog: LLMModelCatalogConfiguration,
        keychainStore: any LLMKeychainStoring
    ) -> [LLMModelDescriptor] {
        let resolvedChain = modelCatalog.resolvedActiveChain(for: targetAgent, module: .execution)
        if modelCatalog.customConfiguredModelIDs(for: targetAgent, module: .execution) != nil {
            return resolvedChain
        }
        let hasCreds: ([LLMModelDescriptor]) -> Bool = {
            $0.contains { (try? keychainStore.loadAPIKey(forModelID: $0.id))?.trimmedNonEmpty != nil }
        }
        if hasCreds(resolvedChain) {
            return resolvedChain
        }
        let mainThinking = modelCatalog.resolvedActiveChain(for: .defaultRoot, module: .thinking)
        return hasCreds(mainThinking) ? mainThinking : (resolvedChain.isEmpty ? mainThinking : resolvedChain)
    }
}

extension RuntimeTurnOrchestrator {
    func makePermissionGate(
        for input: RuntimeTurnOrchestrationInput,
        decisionChain: [LLMModelDescriptor]
    ) -> CommandPermissionExecutionGate {
        let decisionsExecutor = DecisionsChainExecutor(
            keychainStore: keychainStore,
            decisionsClient: decisionsClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: input.rateLimitMode
        )
        return CommandPermissionExecutionGate(
            safetyClassifier: StatelessCommandSafetyClassifier(
                decisionsExecutor: decisionsExecutor,
                fallbackDecisionChain: decisionChain
            ),
            permissionModeProvider: { input.localPermissionMode },
            decisionChainProvider: { Self.resolveDecisionChain(for: $0, in: input.modelCatalog) },
            stickyReadOnlyChecker: { input.activeStickyModesByAgentCode[$0.code] != nil },
            homeDirectoryURL: homeDirectoryURL,
            escalationHandler: escalationHandler,
            interventionLogger: { [kernel = self.kernel, sessionID = input.sessionID] record in
                try? await kernel.emitRuntimeLog(record, sessionID: sessionID)
            }
        )
    }

    func makeToolDispatcher(
        for input: RuntimeTurnOrchestrationInput,
        permissionGate: CommandPermissionExecutionGate,
        callbacks: AgentKernelTurnCallbacks,
        subagentBridge: SubagentRuntimeUIBridge?
    ) -> AgentToolDispatcher {
        let subagentOrchestrator = SubagentOrchestrationService(
            kernel: kernel,
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            hookDispatcher: hookDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            mcpSessionPool: mcpSessionPool,
            mcpDisclosureCompiler: mcpDisclosureCompiler,
            cancellationRegistry: cancellationRegistry,
            workingContextTracker: subagentContextTracker,
            uiBridge: subagentBridge ?? makeDefaultSubagentBridge(for: input, callbacks: callbacks),
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            browserSessionRegistry: browserSessionRegistry
        )
        return AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: MCPToolCallExecutor(
                sessionPool: mcpSessionPool,
                disclosureCompiler: mcpDisclosureCompiler,
                dlpScrubber: zeroTrustDependencies.dlpScrubber ?? OutputDLPScrubber()
            ),
            subagentOrchestrator: subagentOrchestrator,
            systemHarnessProvider: systemHarnessProvider,
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            tierRouter: tierRouter,
            routingContextProvider: routingContextProvider,
            shadowDryRunService: shadowDryRunService,
            onShadowDeltaStaged: onShadowDeltaStaged,
            onShadowDeltaAutoCommitted: onShadowDeltaAutoCommitted,
            browserSessionRegistry: browserSessionRegistry,
            zeroTrustDependencies: zeroTrustDependencies,
            readCacheStore: kernel.readCacheStore,
            onContextNodeQueried: { [eventBus = kernel.eventBus] sessionID, actorTag, nodeID in
                eventBus.publishContextQueryPulse(
                    ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: actorTag, nodeID: nodeID)
                )
            }
        )
    }

    private func markSubagentStopped(sessionID: UUID, actorTag: AgentActorTag) async {
        _ = subagentContextTracker.recordDelegationFinished(
            sessionID: sessionID,
            actorTag: actorTag,
            finalState: .stopped
        )
        await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: actorTag)
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: sessionID,
            actorTag: actorTag,
            state: .stopped,
            resetMemory: false
        )
    }

    private func currentSquadSnapshot(
        sessionID: UUID,
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) -> RuntimeSubagentSquadSnapshot {
        let declared = systemHarnessProvider.declaredSquadAgents
        return RuntimeSubagentSquadSnapshot(
            lifecycleStates: subagentContextTracker.statesBySubagent(sessionID: sessionID, declaredAgents: declared),
            workingContexts: subagentContextTracker.snapshotsBySubagent(sessionID: sessionID, declaredAgents: declared),
            telemetryByAgent: telemetryByAgent
        )
    }

    private func makeDefaultSubagentBridge(
        for input: RuntimeTurnOrchestrationInput,
        callbacks: AgentKernelTurnCallbacks
    ) -> SubagentRuntimeUIBridge {
        SubagentRuntimeUIBridge(
            readSessionSnapshot: { [systemHarnessProvider, keychainStore] targetAgent in
                let manifest = Self.resolveManifest(
                    for: targetAgent,
                    in: input.agentCatalog,
                    using: systemHarnessProvider
                )
                let disabledIDs = Self.resolveDisabledHarnessIDs(
                    for: targetAgent,
                    explicitOverrides: input.disabledHarnessIDsByAgentCode,
                    in: input.agentCatalog,
                    harnessCatalog: input.harnessCatalog
                )
                let activeMCPServers = input.harnessCatalog.mcpServers
                    .filter { !disabledIDs.contains($0.id) }
                    .map(\.id)
                let fallbackBoundMCP = activeMCPServers.isEmpty
                    ? manifest.boundMCPServers.filter { !disabledIDs.contains($0) }
                    : activeMCPServers
                let boundMCP = systemHarnessProvider.roleSpec(for: targetAgent).mcpAccessPolicy.allowsMCPAccess
                    ? fallbackBoundMCP
                    : []
                return SubagentRuntimeSessionSnapshot(
                    manifest: manifest,
                    disabledHarnessIDs: disabledIDs,
                    boundMCPServerNames: boundMCP,
                    harnessCatalog: input.harnessCatalog,
                    mcpSnapshots: input.mcpSnapshots,
                    executionChain: Self.resolveSubagentExecutionChain(
                        for: targetAgent,
                        in: input.modelCatalog,
                        keychainStore: keychainStore
                    ),
                    decisionChain: Self.resolveDecisionChain(for: targetAgent, in: input.modelCatalog),
                    rateLimitMode: input.rateLimitMode,
                    projectID: input.projectID,
                    projectName: input.projectName
                )
            },
            onActiveModuleChanged: callbacks.onActiveModuleChanged,
            onStreamingStarted: { targetAgent in
                await callbacks.onActiveModuleChanged(targetAgent, .thinking)
            },
            onStreamingChunk: callbacks.onChunkEmitted,
            onStreamingPartialReset: callbacks.onPartialStepReset,
            onStepStarted: callbacks.onStepStarted,
            onStepCompleted: callbacks.onStepCompleted,
            onTelemetryUpdated: callbacks.onTelemetryUpdated
        )
    }
}

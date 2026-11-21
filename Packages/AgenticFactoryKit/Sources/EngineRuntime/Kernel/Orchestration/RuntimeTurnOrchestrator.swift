// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator.swift
// ROLE: Чистый nonisolated фасад исполнения хода вокруг AgentKernel, каскадной остановки [MA]/[SA-N] и отряда субагентов.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI, AppStrings и UI-колбэки вида onXDidChange.
// CONTEXT: Координирует когнитивный цикл, стриминг активных модулей, отмену задач и реконструкцию рабочего контекста субагентов.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Снимок состояний жизненного цикла и рабочих контекстов отряда саб-агентов сессии.
package struct RuntimeSubagentSquadSnapshot: Sendable, Equatable {
    package let lifecycleStates: [AgentActorTag: SubagentLifecycleState]
    package let workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
    package let telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]

    package init(
        lifecycleStates: [AgentActorTag: SubagentLifecycleState],
        workingContexts: [AgentActorTag: SubagentWorkingContextSnapshot],
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]
    ) {
        self.lifecycleStates = lifecycleStates
        self.workingContexts = workingContexts
        self.telemetryByAgent = telemetryByAgent
    }
}

/// Входная спецификация запуска полного хода через `RuntimeTurnOrchestrator`.
package struct RuntimeTurnOrchestrationInput: Sendable {
    package var prompt: String
    package var actorTag: AgentActorTag
    package var engineeringMode: AgentEngineeringMode
    package var rateLimitMode: AgentAPIRateLimitMode
    package var localPermissionMode: AgentLocalPermissionMode
    package var contextGraphMode: AgentContextGraphMode
    package var contextGraph: ContextGraphSnapshot
    package var agentCatalog: AgentCatalogConfiguration
    package var modelCatalog: LLMModelCatalogConfiguration
    package var harnessCatalog: HarnessCatalogSnapshot
    package var mcpSnapshots: [MCPServerSessionSnapshot]
    package var attachments: [AgentArtifactItem]
    package var mentions: [AtMentionAttachment]
    package var contextSupplement: String
    package var parsedSlashInvocation: ParsedSlashCommandInvocation?
    package var activeStickyModesByAgentCode: [String: SessionStickySlashMode]
    package var disabledHarnessIDsByAgentCode: [String: [String]]
    package var activeHookTileIDs: [String]
    package var customHooks: [AgentHookDescriptor]
    package var projectID: UUID?
    package var projectName: String
    package var existingChangedFiles: [AgentChangedFileItem]

    package init(
        prompt: String,
        actorTag: AgentActorTag = .mainAgent,
        engineeringMode: AgentEngineeringMode = .loop,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        localPermissionMode: AgentLocalPermissionMode = .defaultValue,
        contextGraphMode: AgentContextGraphMode = .enabled,
        contextGraph: ContextGraphSnapshot = .empty,
        agentCatalog: AgentCatalogConfiguration,
        modelCatalog: LLMModelCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        mcpSnapshots: [MCPServerSessionSnapshot] = [],
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        contextSupplement: String = "",
        parsedSlashInvocation: ParsedSlashCommandInvocation? = nil,
        activeStickyModesByAgentCode: [String: SessionStickySlashMode] = [:],
        disabledHarnessIDsByAgentCode: [String: [String]] = [:],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        projectID: UUID? = nil,
        projectName: String = SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
        existingChangedFiles: [AgentChangedFileItem] = []
    ) {
        self.prompt = prompt
        self.actorTag = actorTag
        self.engineeringMode = engineeringMode
        self.rateLimitMode = rateLimitMode
        self.localPermissionMode = localPermissionMode
        self.contextGraphMode = contextGraphMode
        self.contextGraph = contextGraph
        self.agentCatalog = agentCatalog
        self.modelCatalog = modelCatalog
        self.harnessCatalog = harnessCatalog
        self.mcpSnapshots = mcpSnapshots
        self.attachments = attachments
        self.mentions = mentions
        self.contextSupplement = contextSupplement
        self.parsedSlashInvocation = parsedSlashInvocation
        self.activeStickyModesByAgentCode = activeStickyModesByAgentCode
        self.disabledHarnessIDsByAgentCode = disabledHarnessIDsByAgentCode
        self.activeHookTileIDs = activeHookTileIDs
        self.customHooks = customHooks
        self.projectID = projectID
        self.projectName = projectName
        self.existingChangedFiles = existingChangedFiles
    }
}

/// Результат выполнения полного конвейера хода в `RuntimeTurnOrchestrator`.
package enum RuntimeTurnOrchestrationOutcome: Sendable, Equatable {
    case blockedByHook(decisions: [AgentHookDecision])
    case acknowledgedOffline(
        userPromptEventID: UUID?,
        decisions: [AgentHookDecision],
        diagnostic: RuntimeDiagnosticCode
    )
    case completedOnline(
        userPromptEventID: UUID?,
        decisions: [AgentHookDecision],
        turnResult: AgentKernelOnlineTurnResult,
        estimatedPreTurnTokens: Int
    )
}

/// Чистый `nonisolated` оркестратор полного хода агента вокруг `AgentKernel`.
package final class RuntimeTurnOrchestrator: Sendable {
    package let kernel: AgentKernel
    package let keychainStore: any LLMKeychainStoring
    package let llmClient: any LLMStreamingClientProtocol
    package let decisionsClient: any LLMDecisionsClientProtocol
    package let hookDispatcher: any AgentHookDispatching
    package let systemHarnessProvider: any SystemHarnessProviding
    package let mcpSessionPool: any MCPSessionPooling
    package let mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    package let contextCompactor: CacheAwareContextCompactor
    package let cancellationRegistry: AgentTurnCancellationRegistry
    package let subagentContextTracker: SubagentWorkingContextTracker
    private let escalationHandler: CommandPermissionExecutionGate.EscalationHandler?
    private let egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
    private let tierRouter: any SandboxTierRouting?
    private let routingContextProvider: RunCommandToolExecutor.RoutingContextProvider?
    private let shadowDryRunService: any ShadowWorkspaceDryRunning?
    private let onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler?
    private let onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler?
    private let browserSessionRegistry: BrowserSessionRegistry?
    private let homeDirectoryURL: URL

    package init(
        kernel: AgentKernel,
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        mcpSessionPool: any MCPSessionPooling,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        contextCompactor: CacheAwareContextCompactor = CacheAwareContextCompactor(),
        cancellationRegistry: AgentTurnCancellationRegistry = AgentTurnCancellationRegistry(),
        subagentContextTracker: SubagentWorkingContextTracker = SubagentWorkingContextTracker(),
        escalationHandler: CommandPermissionExecutionGate.EscalationHandler? = nil,
        egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider? = nil,
        tierRouter: any SandboxTierRouting? = nil,
        routingContextProvider: RunCommandToolExecutor.RoutingContextProvider? = nil,
        shadowDryRunService: any ShadowWorkspaceDryRunning? = nil,
        onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.kernel = kernel
        self.keychainStore = keychainStore
        self.llmClient = llmClient
        self.decisionsClient = decisionsClient
        self.hookDispatcher = hookDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.mcpSessionPool = mcpSessionPool
        self.mcpDisclosureCompiler = mcpDisclosureCompiler
        self.contextCompactor = contextCompactor
        self.cancellationRegistry = cancellationRegistry
        self.subagentContextTracker = subagentContextTracker
        self.escalationHandler = escalationHandler
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.tierRouter = tierRouter
        self.routingContextProvider = routingContextProvider
        self.shadowDryRunService = shadowDryRunService
        self.onShadowDeltaStaged = onShadowDeltaStaged
        self.onShadowDeltaAutoCommitted = onShadowDeltaAutoCommitted
        self.browserSessionRegistry = browserSessionRegistry
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Исполняет полный конвейер хода: `UserPromptSubmit` -> оффлайн/онлайн ветвление -> сборка `AgentToolDispatcher`,
    /// прав, `[DEC]` и саб-агентов -> `AgentKernel`.
    package func executeTurn(
        _ input: RuntimeTurnOrchestrationInput,
        callbacks: AgentKernelTurnCallbacks = .noop,
        subagentBridge: SubagentRuntimeUIBridge? = nil
    ) async throws -> RuntimeTurnOrchestrationOutcome {
        let thinkingChain = input.modelCatalog.resolvedActiveChain(for: input.actorTag, module: .thinking)
        let hasActiveModels = !thinkingChain.isEmpty
        let submission = try await kernel.submitUserPrompt(
            input.prompt,
            attachments: input.attachments,
            mentions: input.mentions,
            slashCommandSlug: input.parsedSlashInvocation?.explicitDescriptor?.slug,
            actorTag: input.actorTag,
            activeHookTileIDs: input.activeHookTileIDs,
            customHooks: input.customHooks,
            emitOfflineAcknowledgementLog: !hasActiveModels
        )
        guard submission.decisions.allSatisfy(\.isAllowed) else {
            return .blockedByHook(decisions: submission.decisions)
        }
        guard hasActiveModels else {
            return .acknowledgedOffline(
                userPromptEventID: submission.eventID,
                decisions: submission.decisions,
                diagnostic: .llmNoModelConfigured
            )
        }

        let executionChain = Self.resolveExecutionChain(
            for: input.actorTag, engineeringMode: input.engineeringMode, thinkingChain: thinkingChain,
            in: input.modelCatalog
        )
        let decisionChain = Self.resolveDecisionChain(for: input.actorTag, in: input.modelCatalog)
        let disabledIDs = Self.resolveDisabledHarnessIDs(
            for: input.actorTag,
            explicitOverrides: input.disabledHarnessIDsByAgentCode,
            in: input.agentCatalog,
            harnessCatalog: input.harnessCatalog
        )
        let manifest = Self.resolveManifest(for: input.actorTag, in: input.agentCatalog, using: systemHarnessProvider)

        let decisionsExecutor = DecisionsChainExecutor(
            keychainStore: keychainStore, decisionsClient: decisionsClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator, rateLimitMode: input.rateLimitMode
        )
        let permissionGate = CommandPermissionExecutionGate(
            safetyClassifier: StatelessCommandSafetyClassifier(
                decisionsExecutor: decisionsExecutor,
                fallbackDecisionChain: decisionChain
            ),
            permissionModeProvider: { input.localPermissionMode },
            decisionChainProvider: { Self.resolveDecisionChain(for: $0, in: input.modelCatalog) },
            stickyReadOnlyChecker: { input.activeStickyModesByAgentCode[$0.code] != nil },
            homeDirectoryURL: homeDirectoryURL,
            escalationHandler: escalationHandler,
            interventionLogger: { [kernel = self.kernel] record in
                try? await kernel.emitRuntimeLog(record)
            }
        )

        let subagentOrchestrator = SubagentOrchestrationService(
            kernel: kernel, keychainStore: keychainStore, llmClient: llmClient, decisionsClient: decisionsClient,
            hookDispatcher: hookDispatcher, systemHarnessProvider: systemHarnessProvider,
            mcpSessionPool: mcpSessionPool,
            mcpDisclosureCompiler: mcpDisclosureCompiler, cancellationRegistry: cancellationRegistry,
            workingContextTracker: subagentContextTracker, uiBridge: subagentBridge ?? makeDefaultSubagentBridge(
                for: input,
                callbacks: callbacks
            ),
            permissionGate: permissionGate, egressProxyEndpointProvider: egressProxyEndpointProvider,
            browserSessionRegistry: browserSessionRegistry
        )
        let toolDispatcher = AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: MCPToolCallExecutor(
                sessionPool: mcpSessionPool,
                disclosureCompiler: mcpDisclosureCompiler
            ),
            subagentOrchestrator: subagentOrchestrator, systemHarnessProvider: systemHarnessProvider,
            permissionGate: permissionGate, egressProxyEndpointProvider: egressProxyEndpointProvider,
            tierRouter: tierRouter, routingContextProvider: routingContextProvider,
            shadowDryRunService: shadowDryRunService,
            onShadowDeltaStaged: onShadowDeltaStaged, onShadowDeltaAutoCommitted: onShadowDeltaAutoCommitted,
            browserSessionRegistry: browserSessionRegistry, readCacheStore: kernel.readCacheStore,
            onContextNodeQueried: { [eventBus = kernel.eventBus] sessionID, actorTag, nodeID in
                eventBus.publishContextQueryPulse(
                    ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: actorTag, nodeID: nodeID)
                )
            }
        )

        let estimatedPreTurnTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: manifest.systemPrompt,
            messages: [LLMChatMessage(role: .user, content: input.prompt + input.contextSupplement)]
        )
        let onlineRequest = AgentKernelOnlineTurnRequest(
            actorTag: input.actorTag, engineeringMode: input.engineeringMode, thinkingChain: thinkingChain,
            executionChain: executionChain, decisionChain: decisionChain, fallbackPromptText: input.prompt,
            contextSupplement: input.contextSupplement, currentTurnAttachments: input.attachments,
            activeHookTileIDs: input.activeHookTileIDs, customHooks: input.customHooks,
            parsedInvocation: input.parsedSlashInvocation,
            activeStickyMode: input.activeStickyModesByAgentCode[input.actorTag.code],
            manifest: manifest, disabledHarnessIDs: disabledIDs, harnessCatalog: input.harnessCatalog,
            mcpSnapshots: input.mcpSnapshots, contextGraph: input.contextGraph,
            contextGraphMode: input.contextGraphMode,
            localPermissionMode: input.localPermissionMode, rateLimitMode: input.rateLimitMode,
            projectID: input.projectID, projectName: input.projectName, existingChangedFiles: input.existingChangedFiles
        )

        let turnResult = try await kernel.executeOnlineTurn(
            onlineRequest, toolDispatcher: toolDispatcher, keychainStore: keychainStore, llmClient: llmClient,
            decisionsClient: decisionsClient, mcpDisclosureCompiler: mcpDisclosureCompiler,
            cancellationRegistry: cancellationRegistry, callbacks: callbacks
        )
        return .completedOnline(
            userPromptEventID: submission.eventID, decisions: submission.decisions,
            turnResult: turnResult, estimatedPreTurnTokens: estimatedPreTurnTokens
        )
    }

    /// Гранулярно или каскадно останавливает выбранного агента в рамках сессии.
    package func stopAgent(sessionID: UUID, actorTag: AgentActorTag) async {
        let activeBeforeCancel = cancellationRegistry.activeAgents(in: sessionID)
        let wasRegistered = activeBeforeCancel.contains(actorTag)
        cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)

        if actorTag == .mainAgent {
            for subagent in systemHarnessProvider.declaredSquadAgents where subagent.isSubAgent {
                let isWorking = subagentContextTracker
                    .lifecycleState(sessionID: sessionID, actorTag: subagent) == .working
                if isWorking, !activeBeforeCancel.contains(subagent) {
                    _ = subagentContextTracker.recordDelegationFinished(
                        sessionID: sessionID,
                        actorTag: subagent,
                        finalState: .stopped
                    )
                    await kernel.endAgentTurnExecution(subagent)
                    _ = try? await kernel.recordSubagentLifecycleTransition(
                        actorTag: subagent,
                        state: .stopped,
                        resetMemory: false
                    )
                }
            }
            return
        }

        if actorTag.isSubAgent, !wasRegistered,
           subagentContextTracker.lifecycleState(sessionID: sessionID, actorTag: actorTag) == .working {
            _ = subagentContextTracker.recordDelegationFinished(
                sessionID: sessionID,
                actorTag: actorTag,
                finalState: .stopped
            )
            await kernel.endAgentTurnExecution(actorTag)
            _ = try? await kernel.recordSubagentLifecycleTransition(
                actorTag: actorTag,
                state: .stopped,
                resetMemory: false
            )
        }
    }

    /// Переводит резидентного саб-агента в состояние `Sleep`, инвалидируя его 5-контурные кэши и рабочее окно
    /// контекста.
    package func putSubagentToSleep(sessionID: UUID, actorTag: AgentActorTag) async -> RuntimeSubagentSquadSnapshot {
        if actorTag.isSubAgent {
            if cancellationRegistry.activeAgents(in: sessionID).contains(actorTag) {
                cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)
            }
            await kernel.endAgentTurnExecution(actorTag)
            subagentContextTracker.resetSubagentToSleep(sessionID: sessionID, actorTag: actorTag)
            _ = try? await kernel.recordSubagentLifecycleTransition(
                actorTag: actorTag,
                state: .sleeping,
                resetMemory: true
            )
        }
        let telemetry = await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
        return currentSquadSnapshot(sessionID: sessionID, telemetryByAgent: telemetry)
    }

    /// Реконструирует состояния отряда саб-агентов из `JSONL`-журналов сессии и возвращает консолидированный снимок.
    package func reconstructSquadState(
        sessionID: UUID, workspaceRootURL: URL?, contextGraph: ContextGraphSnapshot = .empty
    ) async -> RuntimeSubagentSquadSnapshot {
        let declaredAgents = systemHarnessProvider.declaredSquadAgents
        var eventsBySubagent: [AgentActorTag: [AgentSessionEvent]] = [:]
        for agent in declaredAgents where agent.isSubAgent {
            eventsBySubagent[agent] = await (try? kernel.catalogService.sessionStore.loadEvents(
                sessionID: sessionID,
                actorTag: agent
            )) ?? []
        }
        let telemetry = await kernel.loadSessionTelemetrySnapshots(sessionID: sessionID, agents: declaredAgents)
        await subagentContextTracker.reconstructSession(
            sessionID: sessionID, declaredAgents: declaredAgents, eventsByAgent: eventsBySubagent,
            telemetryByAgent: telemetry, activeExecutingAgents: kernel.activeExecutingAgents,
            workspaceRootURL: workspaceRootURL, contextGraph: contextGraph
        )
        return currentSquadSnapshot(sessionID: sessionID, telemetryByAgent: telemetry)
    }

    /// Синхронизирует ролевые привязки Харнеса (`Rules / Skills / Hooks / MCP`) для всего отряда с учётом
    /// `mcpAccessPolicy`.
    package func syncSquadHarnessBindings(
        from scannedCatalog: HarnessCatalogSnapshot,
        disabledOverridesByAgentCode: [String: [String]] = [:],
        in catalog: inout AgentCatalogConfiguration
    ) {
        for spec in systemHarnessProvider.declaredSquadSpecs where catalog.manifest(for: spec.actorTag) == nil {
            catalog.upsertAgent(AgentManifestDescriptor.defaultManifest(
                for: spec.actorTag,
                using: systemHarnessProvider,
                updatedAt: Date()
            ))
        }
        for spec in systemHarnessProvider.declaredSquadSpecs {
            let disabledIDs = Self.resolveDisabledHarnessIDs(
                for: spec.actorTag, explicitOverrides: disabledOverridesByAgentCode, in: catalog
            )
            catalog.applyHarnessBindings(from: scannedCatalog, disabledHarnessIDs: disabledIDs, for: spec.actorTag)
            if !spec.mcpAccessPolicy.allowsMCPAccess {
                var updated = Self.resolveManifest(for: spec.actorTag, in: catalog, using: systemHarnessProvider)
                if !updated.boundMCPServers.isEmpty {
                    updated.boundMCPServers = []
                    catalog.upsertAgent(updated)
                }
            }
        }
    }

    package static func resolveManifest(
        for actorTag: AgentActorTag, in catalog: AgentCatalogConfiguration, using provider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        catalog.manifest(for: actorTag)
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: provider, updatedAt: Date())
    }

    package static func resolveDecisionChain(
        for actorTag: AgentActorTag, in modelCatalog: LLMModelCatalogConfiguration
    ) -> [LLMModelDescriptor] {
        let direct = modelCatalog.resolvedActiveChain(for: actorTag, module: .decision)
        return (!direct.isEmpty || actorTag == .mainAgent) ? direct : modelCatalog.resolvedActiveChain(
            for: .mainAgent,
            module: .decision
        )
    }

    package static func resolveExecutionChain(
        for actorTag: AgentActorTag, engineeringMode: AgentEngineeringMode,
        thinkingChain: [LLMModelDescriptor], in modelCatalog: LLMModelCatalogConfiguration
    ) -> [LLMModelDescriptor] {
        let customExecIDs = modelCatalog.customConfiguredModelIDs(for: actorTag, module: .execution) ?? []
        let hasDedicated = !customExecIDs.isEmpty || modelCatalog.hasProfileModels(for: .execution)
        return switch engineeringMode {
        case .loop: hasDedicated ? modelCatalog.resolvedActiveChain(for: actorTag, module: .execution) : thinkingChain
        case .graph: modelCatalog.resolvedActiveChain(for: actorTag, module: .execution)
        }
    }

    package static func resolveDisabledHarnessIDs(
        for actorTag: AgentActorTag,
        explicitOverrides: [String: [String]] = [:],
        in catalog: AgentCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot? = nil
    ) -> Set<String> {
        var sessionDisabledByAgent: [AgentActorTag: Set<String>] = [:]
        for (code, ids) in explicitOverrides {
            if let tag = AgentActorTag.parse(code: code) {
                sessionDisabledByAgent[tag] = Set(ids)
            }
        }
        var roleDefaultDisabledByAgent: [AgentActorTag: Set<String>] = [:]
        for manifest in catalog.agents {
            if manifest.actorTag == .mainAgent || manifest.hasCustomHarnessDefaults {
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

    package static func resolveSubagentExecutionChain(
        for targetAgent: AgentActorTag, in modelCatalog: LLMModelCatalogConfiguration,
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
        let mainThinking = modelCatalog.resolvedActiveChain(for: .mainAgent, module: .thinking)
        return hasCreds(mainThinking) ? mainThinking : (resolvedChain.isEmpty ? mainThinking : resolvedChain)
    }

    private func currentSquadSnapshot(sessionID: UUID,
                                      telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot])
        -> RuntimeSubagentSquadSnapshot {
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
                    manifest: manifest, disabledHarnessIDs: disabledIDs, boundMCPServerNames: boundMCP,
                    harnessCatalog: input.harnessCatalog, mcpSnapshots: input.mcpSnapshots,
                    executionChain: Self.resolveSubagentExecutionChain(
                        for: targetAgent,
                        in: input.modelCatalog,
                        keychainStore: keychainStore
                    ),
                    decisionChain: Self.resolveDecisionChain(for: targetAgent, in: input.modelCatalog),
                    rateLimitMode: input.rateLimitMode, projectID: input.projectID, projectName: input.projectName
                )
            },
            onActiveModuleChanged: callbacks.onActiveModuleChanged,
            onStepStarted: callbacks.onStepStarted,
            onStepCompleted: callbacks.onStepCompleted,
            onTelemetryUpdated: callbacks.onTelemetryUpdated
        )
    }
}

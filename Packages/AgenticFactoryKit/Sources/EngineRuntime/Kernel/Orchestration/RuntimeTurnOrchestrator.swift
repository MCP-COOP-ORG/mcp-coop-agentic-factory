// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator.swift
// ROLE: Чистый nonisolated фасад исполнения хода вокруг AgentKernel, каскадной остановки дерева агентов и отряда субагентов.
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
    package var sessionID: UUID
    package var userPromptEventID: UUID?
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
    package var maxDelegationDepth: Int
    package var steeringScope: ContextSteeringScope?
    package var activeProjectLessons: [ProjectLessonRecord]

    package init(
        sessionID: UUID,
        userPromptEventID: UUID? = nil,
        prompt: String,
        actorTag: AgentActorTag = .defaultRoot,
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
        existingChangedFiles: [AgentChangedFileItem] = [],
        maxDelegationDepth: Int = AgentToolTokens.defaultMaxDelegationDepth,
        steeringScope: ContextSteeringScope? = nil,
        activeProjectLessons: [ProjectLessonRecord] = []
    ) {
        self.sessionID = sessionID
        self.userPromptEventID = userPromptEventID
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
        self.maxDelegationDepth = maxDelegationDepth
        self.steeringScope = steeringScope
        self.activeProjectLessons = activeProjectLessons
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
    package let cancellationRegistry: AgentTurnCancellationRegistry
    package let subagentContextTracker: SubagentWorkingContextTracker
    package let agentTreeRegistry: SessionAgentTreeRegistry
    package let disjointPathGuard: DisjointPathOwnershipGuard
    let escalationHandler: CommandPermissionExecutionGate.EscalationHandler?
    let egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
    package let tierRouter: any SandboxTierRouting?
    let routingContextProvider: RunCommandToolExecutor.RoutingContextProvider?
    let shadowDryRunService: any ShadowWorkspaceDryRunning?
    let onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler?
    let onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler?
    let browserSessionRegistry: BrowserSessionRegistry?
    let zeroTrustDependencies: ZeroTrustRuntimeDependencies
    let homeDirectoryURL: URL

    package init(
        kernel: AgentKernel,
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        mcpSessionPool: any MCPSessionPooling,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        cancellationRegistry: AgentTurnCancellationRegistry = AgentTurnCancellationRegistry(),
        subagentContextTracker: SubagentWorkingContextTracker = SubagentWorkingContextTracker(),
        agentTreeRegistry: SessionAgentTreeRegistry? = nil,
        disjointPathGuard: DisjointPathOwnershipGuard? = nil,
        escalationHandler: CommandPermissionExecutionGate.EscalationHandler? = nil,
        egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider? = nil,
        tierRouter: any SandboxTierRouting? = SandboxTierRouter(),
        routingContextProvider: RunCommandToolExecutor.RoutingContextProvider? = nil,
        shadowDryRunService: any ShadowWorkspaceDryRunning? = nil,
        onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        zeroTrustDependencies: ZeroTrustRuntimeDependencies = ZeroTrustRuntimeDependencies(),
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
        self.cancellationRegistry = cancellationRegistry
        self.subagentContextTracker = subagentContextTracker
        self.agentTreeRegistry = agentTreeRegistry ?? SessionAgentTreeRegistry(
            systemHarnessProvider: systemHarnessProvider
        )
        self.disjointPathGuard = disjointPathGuard ?? DisjointPathOwnershipGuard(
            snapshotService: kernel.workspaceSnapshotService
        )
        self.escalationHandler = escalationHandler
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.tierRouter = tierRouter
        self.routingContextProvider = routingContextProvider
        self.shadowDryRunService = shadowDryRunService
        self.onShadowDeltaStaged = onShadowDeltaStaged
        self.onShadowDeltaAutoCommitted = onShadowDeltaAutoCommitted
        self.browserSessionRegistry = browserSessionRegistry
        self.zeroTrustDependencies = zeroTrustDependencies
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Исполняет полный конвейер хода: `UserPromptSubmit` -> оффлайн/онлайн ветвление -> сборка `AgentToolDispatcher`,
    /// прав, `Decide` и саб-агентов -> `AgentKernel`.
    package func executeTurn(
        _ input: RuntimeTurnOrchestrationInput,
        callbacks: AgentKernelTurnCallbacks = .noop,
        subagentBridge: SubagentRuntimeUIBridge? = nil
    ) async throws -> RuntimeTurnOrchestrationOutcome {
        let thinkingChain = input.modelCatalog.resolvedActiveChain(for: input.actorTag, module: .thinking)
        let hasActiveModels = !thinkingChain.isEmpty
        let submission = try await kernel.submitUserPrompt(
            input.prompt,
            sessionID: input.sessionID,
            eventID: input.userPromptEventID ?? UUID(),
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

        let decisionChain = Self.resolveDecisionChain(for: input.actorTag, in: input.modelCatalog)
        agentTreeRegistry.updateMaxDelegationDepth(
            sessionID: input.sessionID,
            maxDelegationDepth: input.maxDelegationDepth
        )
        let manifest = Self.resolveManifest(for: input.actorTag, in: input.agentCatalog, using: systemHarnessProvider)
        let permissionGate = makePermissionGate(for: input, decisionChain: decisionChain)
        let toolDispatcher = makeToolDispatcher(
            for: input, permissionGate: permissionGate, callbacks: callbacks, subagentBridge: subagentBridge
        )
        let effectiveSupplement = Self.effectiveContextSupplement(for: input)
        let estimatedPreTurnTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: manifest.systemPrompt,
            messages: [LLMChatMessage(role: .user, content: input.prompt + effectiveSupplement)]
        )
        let onlineRequest = makeOnlineTurnRequest(
            input: input, turnID: submission.eventID, thinkingChain: thinkingChain,
            decisionChain: decisionChain, manifest: manifest, effectiveContextSupplement: effectiveSupplement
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

    static func effectiveContextSupplement(for input: RuntimeTurnOrchestrationInput) -> String {
        let effectiveGraph = input.contextGraphMode.isEnabled ? input.contextGraph : .empty
        var tailBlocks: [String] = []
        if let steeringXML = input.steeringScope?.renderTailXML(in: effectiveGraph) {
            tailBlocks.append(steeringXML)
        }
        let lessonSelector = ProjectLessonSelector()
        let selectedLessons = lessonSelector.selectActiveLessons(
            from: input.activeProjectLessons,
            steeringScope: input.steeringScope,
            contextGraph: effectiveGraph
        )
        if let lessonsXML = lessonSelector.renderTailXML(for: selectedLessons) {
            tailBlocks.append(lessonsXML)
        }
        guard !tailBlocks.isEmpty else {
            return input.contextSupplement
        }
        let tailText = tailBlocks.joined(separator: AgentToolTokens.paragraphSeparator)
        guard !input.contextSupplement.isEmpty else {
            return "\(AgentToolTokens.paragraphSeparator)\(tailText)"
        }
        return "\(input.contextSupplement)\(AgentToolTokens.paragraphSeparator)\(tailText)"
    }

    private func makeOnlineTurnRequest(
        input: RuntimeTurnOrchestrationInput,
        turnID: UUID?,
        thinkingChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor],
        manifest: AgentManifestDescriptor,
        effectiveContextSupplement: String
    ) -> AgentKernelOnlineTurnRequest {
        let executionChain = Self.resolveExecutionChain(
            for: input.actorTag, engineeringMode: input.engineeringMode, thinkingChain: thinkingChain,
            in: input.modelCatalog
        )
        let disabledIDs = Self.resolveDisabledHarnessIDs(
            for: input.actorTag,
            explicitOverrides: input.disabledHarnessIDsByAgentCode,
            in: input.agentCatalog
        )
        return AgentKernelOnlineTurnRequest(
            sessionID: input.sessionID, turnID: turnID,
            actorTag: input.actorTag, engineeringMode: input.engineeringMode, thinkingChain: thinkingChain,
            executionChain: executionChain, decisionChain: decisionChain, fallbackPromptText: input.prompt,
            contextSupplement: effectiveContextSupplement, currentTurnAttachments: input.attachments,
            activeHookTileIDs: input.activeHookTileIDs, customHooks: input.customHooks,
            parsedInvocation: input.parsedSlashInvocation,
            activeStickyMode: input.activeStickyModesByAgentCode[input.actorTag.code],
            manifest: manifest, disabledHarnessIDs: disabledIDs, harnessCatalog: input.harnessCatalog,
            mcpSnapshots: input.mcpSnapshots, contextGraph: input.contextGraph,
            contextGraphMode: input.contextGraphMode,
            localPermissionMode: input.localPermissionMode, rateLimitMode: input.rateLimitMode,
            projectID: input.projectID, projectName: input.projectName,
            existingChangedFiles: input.existingChangedFiles,
            steeringScope: input.steeringScope
        )
    }
}

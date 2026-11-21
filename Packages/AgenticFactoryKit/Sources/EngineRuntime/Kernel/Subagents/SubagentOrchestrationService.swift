// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService.swift
// ROLE: Фоновый сервис автономного исполнения субагентов с трансляцией активного когнитивного модуля и гранулярной отменой.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI и AppStrings; взаимодействие с UI строго через асинхронный SubagentRuntimeUIBridge.
// CONTEXT: Исполняет делегированные задачи субагентов и пробрасывает живые сигналы модулей и шагов в мост оркестрации.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Сервис оркестрации автономного `Loop`-цикла резидентных саб-агентов (`Explorer`, `Implementer`, `Reviewer`,
/// `Browser`).
package final class SubagentOrchestrationService: SubagentOrchestrating, Sendable {
    enum Tokens {
        static let mainAgentRejectedPrefix = "Cannot delegate to Orchestrator ([MA]). Available resident subagents: "
        static let unknownSubagentPrefix = "Unknown subagent identifier '"
        static let unknownSubagentInfix = "'. Available resident subagents: "
        static let subagentBusyPrefix = "Subagent "
        static let subagentBusySuffix = " is already executing a turn. Wait for completion or target another subagent."
        static let allowedPathsDirectiveHeader = "\n\n[Allowed Paths Scope]: "
        static let targetNodesDirectiveHeader = "\n[Scoped .context/ Nodes]: "
        static let rolePairOpen = " ("
        static let rolePairClose = ")"
    }

    let kernel: AgentKernel
    private let keychainStore: any LLMKeychainStoring
    private let llmClient: any LLMStreamingClientProtocol
    private let decisionsClient: any LLMDecisionsClientProtocol
    private let hookDispatcher: any AgentHookDispatching
    let systemHarnessProvider: any SystemHarnessProviding
    private let promptBuilder: HarnessSystemPromptBuilder
    private let mcpSessionPool: any MCPSessionPooling
    private let mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    private let cancellationRegistry: AgentTurnCancellationRegistry
    let workingContextTracker: SubagentWorkingContextTracker
    let uiBridge: SubagentRuntimeUIBridge
    private let permissionGate: any CommandPermissionGating?
    private let egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?
    private let browserSessionRegistry: BrowserSessionRegistry?

    package init(
        kernel: AgentKernel,
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        promptBuilder: HarnessSystemPromptBuilder? = nil,
        mcpSessionPool: any MCPSessionPooling,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        cancellationRegistry: AgentTurnCancellationRegistry,
        workingContextTracker: SubagentWorkingContextTracker,
        uiBridge: SubagentRuntimeUIBridge,
        permissionGate: any CommandPermissionGating? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil
    ) {
        self.kernel = kernel
        self.keychainStore = keychainStore
        self.llmClient = llmClient
        self.decisionsClient = decisionsClient
        self.hookDispatcher = hookDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.promptBuilder = promptBuilder ?? HarnessSystemPromptBuilder(systemHarnessProvider: systemHarnessProvider)
        self.mcpSessionPool = mcpSessionPool
        self.mcpDisclosureCompiler = mcpDisclosureCompiler
        self.cancellationRegistry = cancellationRegistry
        self.workingContextTracker = workingContextTracker
        self.uiBridge = uiBridge
        self.permissionGate = permissionGate
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.browserSessionRegistry = browserSessionRegistry
    }

    package func executeDelegation(
        callID: String,
        rawAgentIdentifier: String,
        objective: String,
        targetContextNodeIDs: [String],
        allowedRelativePaths: [String],
        resetContext: Bool,
        parentContext: AgentToolExecutionContext
    ) async -> AgentToolResult {
        let trimmedAgent = rawAgentIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let roleSpec = systemHarnessProvider.resolveSubagent(by: trimmedAgent) else {
            let rosterDescription = formatAvailableSubagentsRoster()
            let isMainAgentTarget = (AgentActorTag.parse(code: trimmedAgent) == .mainAgent)
                ||
                (trimmedAgent
                    .caseInsensitiveCompare(SubagentOrchestrationTokens.orchestratorRoleSlug) == .orderedSame)
            let message = isMainAgentTarget
                ? "\(Tokens.mainAgentRejectedPrefix)\(rosterDescription)"
                : "\(Tokens.unknownSubagentPrefix)\(trimmedAgent)\(Tokens.unknownSubagentInfix)\(rosterDescription)"
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: message,
                isError: true
            )
        }

        let targetAgent = roleSpec.actorTag
        let sessionID = parentContext.sessionID
        let delegationRequest = SubagentDelegationRequest(
            targetAgent: targetAgent,
            roleSlug: roleSpec.roleSlug,
            objective: objective,
            targetContextNodeIDs: targetContextNodeIDs,
            allowedRelativePaths: allowedRelativePaths,
            resetContext: resetContext
        )

        do {
            _ = try await kernel.beginAgentTurnExecution(targetAgent)
        } catch {
            let busyMsg = "\(Tokens.subagentBusyPrefix)\(targetAgent.bracketedBadge) \(roleSpec.displayName)\(Tokens.subagentBusySuffix)"
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: busyMsg,
                isError: true
            )
        }

        let formattedBrief = Self.formatInboundBrief(
            objective: objective,
            allowedPaths: allowedRelativePaths,
            targetNodes: targetContextNodeIDs
        )

        let promptEventID: UUID
        do {
            let (_, recordedPromptID) = try await kernel.recordSubagentDelegationStart(
                request: delegationRequest,
                formattedPrompt: formattedBrief
            )
            promptEventID = recordedPromptID
        } catch {
            await kernel.endAgentTurnExecution(targetAgent)
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: error.localizedDescription,
                isError: true
            )
        }

        let liveGraph = parentContext.contextGraphMode.isEnabled ? parentContext.contextGraphSnapshot : .empty
        let resolvedSeedNodes = targetContextNodeIDs.map { raw in
            liveGraph.resolveNode(matching: raw)?.id ?? raw
        }
        let initialBriefTokens = HarnessTokens.estimateTokens(for: formattedBrief)
        _ = workingContextTracker.recordDelegationStarted(
            sessionID: sessionID,
            request: delegationRequest,
            resolvedRecommendedNodeIDs: resolvedSeedNodes,
            estimatedInitialTokens: initialBriefTokens
        )

        let sessionSnapshot = await uiBridge.readSessionSnapshot(targetAgent)
        let baseAuthority = parentContext.workspaceAuthority
        let subagentAuthority: WorkspaceAuthority = roleSpec.filesystemWriteAllowed
            ? baseAuthority
            : WorkspaceAuthority(
                sessionID: baseAuthority.sessionID,
                mode: baseAuthority.mode,
                rootDirectoryURL: baseAuthority.rootDirectoryURL,
                capabilities: baseAuthority.capabilities.subtracting(.writeWorkspace),
                checkoutContext: baseAuthority.checkoutContext,
                isWorkspaceTrusted: baseAuthority.isWorkspaceTrusted
            )

        let filteredMCPSnapshots = MCPToolCallExecutor.filterSnapshots(
            sessionSnapshot.mcpSnapshots,
            policy: roleSpec.mcpAccessPolicy
        )
        let mcpDisclosure: MCPProgressiveDisclosureResult = roleSpec.mcpAccessPolicy.allowsMCPAccess
            ? mcpDisclosureCompiler.compileTools(
                from: filteredMCPSnapshots,
                boundServerNames: sessionSnapshot.boundMCPServerNames,
                moduleKind: .execution,
                isExecutionModuleActive: true
            )
            : .empty

        let promptOutput = promptBuilder.build(
            manifest: sessionSnapshot.manifest,
            harnessCatalog: sessionSnapshot.harnessCatalog,
            disabledHarnessIDs: sessionSnapshot.disabledHarnessIDs,
            includeToolGuidelines: true,
            contextGraph: liveGraph,
            contextGraphMode: parentContext.contextGraphMode,
            moduleKind: .execution,
            engineeringMode: .loop,
            mcpLazyToolsXMLSection: mcpDisclosure.availableToolsXML
        )

        let scopedNodes = workingContextTracker.scopedNodeIDs(
            sessionID: sessionID,
            actorTag: targetAgent,
            additionalNodeIDs: resolvedSeedNodes,
            resetContext: false
        )
        let subagentToolContext = AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: targetAgent,
            workspaceAuthority: subagentAuthority,
            allowedReadOnlySkillDirectoryPaths: promptOutput.allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: parentContext.activeHookTileIDs,
            customHooks: parentContext.customHooks,
            contextGraphSnapshot: liveGraph,
            contextGraphMode: parentContext.contextGraphMode,
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            scopedContextNodeIDs: scopedNodes,
            maxScopedContextDepth: roleSpec.maxContextGraphDepth,
            localPermissionMode: parentContext.localPermissionMode,
            blocksMutatingTools: parentContext.blocksMutatingTools,
            userGoalSummary: objective
        )

        let subagentMCPExecutor = MCPToolCallExecutor(
            sessionPool: mcpSessionPool,
            disclosureCompiler: mcpDisclosureCompiler,
            mcpAccessPolicy: roleSpec.mcpAccessPolicy
        )
        let subagentDispatcher = AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: subagentMCPExecutor,
            subagentOrchestrator: nil,
            systemHarnessProvider: systemHarnessProvider,
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            browserSessionRegistry: browserSessionRegistry,
            allowedToolKinds: Set(roleSpec.allowedToolKinds),
            readCacheStore: kernel.readCacheStore,
            onContextNodeQueried: { [eventBus = kernel.eventBus] sessionID, actorTag, nodeID in
                eventBus.publishContextQueryPulse(
                    ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: actorTag, nodeID: nodeID)
                )
            }
        )

        let chatMessages = await (try? kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: sessionID,
            actorTag: targetAgent,
            artifactStore: kernel.artifactStore
        )) ?? [LLMChatMessage(role: .user, content: formattedBrief)]

        let turnResponseEventID = UUID()
        let activeRunningTurn = AgentTelemetryTurnSummary(
            id: promptEventID,
            turnIndex: sessionSnapshot.nextTurnIndex,
            promptPreview: objective,
            agentActor: targetAgent,
            engineeringMode: .loop,
            startedAt: Date(),
            isRunning: true
        )
        await uiBridge.onStreamingStarted(targetAgent)
        await uiBridge.onSubagentStateUpdated()
        await uiBridge.onTelemetryUpdated(activeRunningTurn)

        let runtimeKernel = kernel
        let tracker = workingContextTracker
        let bridge = uiBridge
        let registry = cancellationRegistry
        let stepCounter = NonisolatedStepIndexCounter()
        let rootURL = subagentAuthority.rootDirectoryURL

        let loopRunner = AgentReActLoopRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            toolDispatcher: subagentDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: kernel.promptCacheCoordinator,
            readCacheStore: kernel.readCacheStore,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: sessionSnapshot.rateLimitMode,
            maxIterations: roleSpec.maxReActIterations
        )

        let (outcome, wasCancelled, _) = await cancellationRegistry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: targetAgent,
            operation: {
                await loopRunner.run(
                    actorTag: targetAgent,
                    initialMessages: chatMessages,
                    systemPrompt: promptOutput.systemPrompt.trimmedNonEmpty,
                    thinkingChain: sessionSnapshot.executionChain,
                    executionChain: sessionSnapshot.executionChain,
                    decisionChain: sessionSnapshot.decisionChain,
                    toolContext: subagentToolContext,
                    mcpToolsByModule: [
                        .thinking: mcpDisclosure.tools,
                        .execution: mcpDisclosure.tools
                    ],
                    onActiveModuleChanged: { moduleKind in
                        await bridge.onActiveModuleChanged(targetAgent, moduleKind)
                    },
                    onChunkEmitted: { chunk in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        await bridge.onStreamingChunk(targetAgent, chunk)
                    },
                    onPartialStepReset: {
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        await bridge.onStreamingPartialReset(targetAgent)
                    },
                    onLogEmitted: { logRecord in
                        try? await runtimeKernel.emitRuntimeLog(logRecord)
                    },
                    onStepStarted: { step in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        await bridge.onStepStarted(targetAgent, step)
                    },
                    onStepCompleted: { step in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        await bridge.onStepCompleted(targetAgent, step)
                    },
                    onCaptureFileCheckpoint: { relativePath in
                        guard let parentEventID = await runtimeKernel.lastSubmittedUserPromptEventID else { return }
                        try? await runtimeKernel.captureFileCheckpointIfNeeded(
                            forTurnUserEventID: parentEventID,
                            relativePath: relativePath
                        )
                    },
                    onTurnCheckpointUpdated: { partialResponse, partialSteps, durationMs, hasFileChanges in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        try? await runtimeKernel.recordAgentResponse(
                            partialResponse,
                            eventID: turnResponseEventID,
                            steps: partialSteps,
                            totalDurationMilliseconds: durationMs,
                            hasFileChangesInTurn: hasFileChanges,
                            actorTag: targetAgent
                        )
                    },
                    onStepTelemetryEmitted: { report in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        let stepIdx = stepCounter.next()
                        let record = AgentTelemetryStepRecord(
                            projectID: sessionSnapshot.projectID,
                            projectName: sessionSnapshot.projectName,
                            sessionID: sessionID,
                            turnID: promptEventID,
                            turnIndex: sessionSnapshot.nextTurnIndex,
                            promptPreview: objective,
                            stepIndex: stepIdx,
                            agentActor: targetAgent,
                            engineeringMode: .loop,
                            moduleKind: report.moduleKind == .decision ? .decision : .execution,
                            providerKind: report.providerKind,
                            modelID: report.modelID,
                            modelDisplayName: report.modelDisplayName,
                            usage: report.usage,
                            systemPromptTokens: report.systemPromptTokens,
                            declaredToolCount: report.declaredToolCount,
                            toolCallsEmittedCount: report.toolCallsEmittedCount,
                            ttftMilliseconds: report.ttftMilliseconds,
                            durationMilliseconds: report.durationMilliseconds,
                            finishStatus: report.finishStatus,
                            cacheAnalytics: report.cacheAnalytics,
                            toolExecutionDurationMilliseconds: report.toolExecutionDurationMilliseconds,
                            toolFailuresCount: report.toolFailuresCount,
                            wasFailoverAttempt: report.wasFailoverAttempt
                        )
                        try? await runtimeKernel.recordTelemetryStep(record)
                        _ = tracker.recordStepWindowTokens(
                            sessionID: sessionID,
                            actorTag: targetAgent,
                            totalWindowTokens: report.usage.totalTokens
                        )
                        await bridge.onSubagentStateUpdated()
                        await bridge.onTelemetryUpdated(activeRunningTurn)
                    },
                    onWorkspaceToolCompleted: { completedCall, completedResult in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        _ = tracker.recordToolCallCompleted(
                            sessionID: sessionID,
                            actorTag: targetAgent,
                            call: completedCall,
                            result: completedResult,
                            workspaceRootURL: rootURL,
                            contextGraph: liveGraph
                        )
                        await bridge.onSubagentStateUpdated()
                    }
                )
            },
            onCancelledFallback: {
                .failed(errorMessage: AgentToolTokens.subagentStoppedByUserNotice)
            }
        )

        await kernel.endAgentTurnExecution(targetAgent)
        await uiBridge.onTelemetryUpdated(nil)

        return await finalizeSubagentTurn(
            callID: callID,
            sessionID: sessionID,
            roleSpec: roleSpec,
            turnResponseEventID: turnResponseEventID,
            outcome: outcome,
            wasCancelled: wasCancelled
        )
    }
}

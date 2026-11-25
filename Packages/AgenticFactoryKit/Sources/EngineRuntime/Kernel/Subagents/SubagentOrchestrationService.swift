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
    let cancellationRegistry: AgentTurnCancellationRegistry
    let workingContextTracker: SubagentWorkingContextTracker
    let uiBridge: SubagentRuntimeUIBridge
    private let permissionGate: any CommandPermissionGating?
    private let egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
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
        egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider? = nil,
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
        _ command: SubagentDelegationCommand
    ) async -> AgentToolResult {
        let callID = command.callID
        let objective = command.objective
        let targetContextNodeIDs = command.targetContextNodeIDs
        let allowedRelativePaths = command.allowedRelativePaths
        let resetContext = command.resetContext
        let parentContext = command.parentContext
        let trimmedAgent = command.rawAgentIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let roleSpec = systemHarnessProvider.resolveSubagent(by: trimmedAgent) else {
            return makeUnknownSubagentResult(callID: callID, trimmedAgent: trimmedAgent)
        }

        let targetAgent = roleSpec.actorTag
        let sessionID = parentContext.sessionID
        let delegationRequest = SubagentDelegationRequest(
            targetAgent: targetAgent, roleSlug: roleSpec.roleSlug, objective: objective,
            targetContextNodeIDs: targetContextNodeIDs, allowedRelativePaths: allowedRelativePaths,
            resetContext: resetContext
        )

        let formattedBrief = Self.formatInboundBrief(
            objective: objective, allowedPaths: allowedRelativePaths, targetNodes: targetContextNodeIDs
        )
        let promptEventID: UUID
        switch await beginAndRecordSubagentTurn(
            sessionID: sessionID, callID: callID, roleSpec: roleSpec,
            delegationRequest: delegationRequest, formattedBrief: formattedBrief
        ) {
        case let .success(recordedPromptID):
            promptEventID = recordedPromptID
        case let .failure(errorResult):
            return errorResult.result
        }

        let prepared = await prepareSubagentExecution(
            roleSpec: roleSpec, delegationRequest: delegationRequest,
            formattedBrief: formattedBrief, parentContext: parentContext
        )
        let turnResponseEventID = UUID()
        let activeRunningTurn = AgentTelemetryTurnSummary(
            id: promptEventID, turnIndex: prepared.sessionSnapshot.nextTurnIndex, promptPreview: objective,
            agentActor: targetAgent, engineeringMode: .loop, startedAt: Date(), isRunning: true
        )
        await uiBridge.onStreamingStarted(targetAgent)
        await uiBridge.onActiveModuleChanged(targetAgent, .thinking)
        await uiBridge.onSubagentStateUpdated()
        await uiBridge.onTelemetryUpdated(activeRunningTurn)

        let (outcome, wasCancelled) = await runSubagentLoop(
            SubagentLoopInput(
                prepared: prepared, roleSpec: roleSpec, objective: objective, promptEventID: promptEventID,
                turnResponseEventID: turnResponseEventID, activeRunningTurn: activeRunningTurn, sessionID: sessionID
            )
        )

        await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: targetAgent)
        await uiBridge.onTelemetryUpdated(nil)

        return await finalizeSubagentTurn(
            callID: callID, sessionID: sessionID, roleSpec: roleSpec,
            turnResponseEventID: turnResponseEventID, outcome: outcome, wasCancelled: wasCancelled
        )
    }
}

struct PreparedSubagentExecution {
    let sessionSnapshot: SubagentRuntimeSessionSnapshot
    let subagentAuthority: WorkspaceAuthority
    let liveGraph: ContextGraphSnapshot
    let mcpDisclosure: MCPProgressiveDisclosureResult
    let promptOutput: HarnessSystemPromptOutput
    let subagentToolContext: AgentToolExecutionContext
    let subagentDispatcher: AgentToolDispatcher
    let chatMessages: [LLMChatMessage]
}

extension SubagentOrchestrationService {
    private func makeUnknownSubagentResult(callID: String, trimmedAgent: String) -> AgentToolResult {
        let rosterDescription = formatAvailableSubagentsRoster()
        let isMainAgentTarget = (AgentActorTag.parse(code: trimmedAgent) == .mainAgent)
            || (trimmedAgent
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

    private func prepareSubagentExecution(
        roleSpec: SystemHarnessAgentRoleSpec,
        delegationRequest: SubagentDelegationRequest,
        formattedBrief: String,
        parentContext: AgentToolExecutionContext
    ) async -> PreparedSubagentExecution {
        let targetAgent = roleSpec.actorTag
        let sessionID = parentContext.sessionID
        let liveGraph = parentContext.contextGraphMode.isEnabled ? parentContext.contextGraphSnapshot : .empty
        let resolvedSeedNodes = delegationRequest.targetContextNodeIDs.map { raw in
            liveGraph.resolveNode(matching: raw)?.id ?? raw
        }
        _ = workingContextTracker.recordDelegationStarted(
            sessionID: sessionID,
            request: delegationRequest,
            resolvedRecommendedNodeIDs: resolvedSeedNodes,
            estimatedInitialTokens: HarnessTokens.estimateTokens(for: formattedBrief)
        )

        let sessionSnapshot = await uiBridge.readSessionSnapshot(targetAgent)
        let baseAuthority = parentContext.workspaceAuthority
        let subagentAuthority: WorkspaceAuthority = roleSpec.filesystemWriteAllowed
            ? baseAuthority
            : WorkspaceAuthority(
                sessionID: baseAuthority.sessionID, mode: baseAuthority.mode,
                rootDirectoryURL: baseAuthority.rootDirectoryURL,
                capabilities: baseAuthority.capabilities.subtracting(.writeWorkspace),
                checkoutContext: baseAuthority.checkoutContext, isWorkspaceTrusted: baseAuthority.isWorkspaceTrusted
            )
        let filteredMCPSnapshots = MCPToolCallExecutor.filterSnapshots(
            sessionSnapshot.mcpSnapshots, policy: roleSpec.mcpAccessPolicy
        )
        let mcpDisclosure: MCPProgressiveDisclosureResult = roleSpec.mcpAccessPolicy.allowsMCPAccess
            ? mcpDisclosureCompiler.compileTools(
                from: filteredMCPSnapshots, boundServerNames: sessionSnapshot.boundMCPServerNames,
                moduleKind: .execution, isExecutionModuleActive: true
            ) : .empty
        let promptOutput = promptBuilder.build(
            manifest: sessionSnapshot.manifest, harnessCatalog: sessionSnapshot.harnessCatalog,
            disabledHarnessIDs: sessionSnapshot.disabledHarnessIDs, includeToolGuidelines: true,
            contextGraph: liveGraph, contextGraphMode: parentContext.contextGraphMode,
            moduleKind: .execution, engineeringMode: .loop, mcpLazyToolsXMLSection: mcpDisclosure.availableToolsXML
        )
        let subagentToolContext = buildSubagentToolContext(
            SubagentToolContextInput(
                roleSpec: roleSpec, delegationRequest: delegationRequest,
                parentContext: parentContext, subagentAuthority: subagentAuthority,
                liveGraph: liveGraph, resolvedSeedNodes: resolvedSeedNodes,
                allowedReadOnlySkillDirectoryPaths: promptOutput.allowedReadOnlySkillDirectoryPaths
            )
        )
        let subagentDispatcher = makeSubagentDispatcher(roleSpec: roleSpec)
        let chatMessages = await (try? kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: sessionID, actorTag: targetAgent, artifactStore: kernel.artifactStore
        )) ?? [LLMChatMessage(role: .user, content: formattedBrief)]

        return PreparedSubagentExecution(
            sessionSnapshot: sessionSnapshot, subagentAuthority: subagentAuthority, liveGraph: liveGraph,
            mcpDisclosure: mcpDisclosure, promptOutput: promptOutput, subagentToolContext: subagentToolContext,
            subagentDispatcher: subagentDispatcher, chatMessages: chatMessages
        )
    }

    private func makeSubagentDispatcher(roleSpec: SystemHarnessAgentRoleSpec) -> AgentToolDispatcher {
        let subagentMCPExecutor = MCPToolCallExecutor(
            sessionPool: mcpSessionPool,
            disclosureCompiler: mcpDisclosureCompiler,
            mcpAccessPolicy: roleSpec.mcpAccessPolicy
        )
        return AgentToolDispatcher(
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
    }

    struct SubagentLoopInput {
        let prepared: PreparedSubagentExecution
        let roleSpec: SystemHarnessAgentRoleSpec
        let objective: String
        let promptEventID: UUID
        let turnResponseEventID: UUID
        let activeRunningTurn: AgentTelemetryTurnSummary
        let sessionID: UUID
    }

    private func runSubagentLoop(
        _ input: SubagentLoopInput
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let prepared = input.prepared
        let roleSpec = input.roleSpec
        let targetAgent = roleSpec.actorTag
        let loopRunner = makeSubagentLoopRunner(prepared: prepared, roleSpec: roleSpec)
        let callbacks = makeSubagentLoopCallbacks(input)
        let res = await cancellationRegistry.runInterruptibleTurn(
            sessionID: input.sessionID, actorTag: targetAgent,
            operation: {
                await loopRunner.run(
                    actorTag: targetAgent, initialMessages: prepared.chatMessages,
                    chains: AgentReActLoopRunner.LoopModelChains(
                        thinkingChain: prepared.sessionSnapshot.executionChain,
                        executionChain: prepared.sessionSnapshot.executionChain,
                        decisionChain: prepared.sessionSnapshot.decisionChain,
                        systemPrompt: prepared.promptOutput.systemPrompt.trimmedNonEmpty
                    ),
                    toolContext: prepared.subagentToolContext,
                    mcpToolsByModule: [
                        .thinking: prepared.mcpDisclosure.tools,
                        .execution: prepared.mcpDisclosure.tools
                    ],
                    callbacks: callbacks
                )
            }, onCancelledFallback: { .failed(errorMessage: AgentToolTokens.subagentStoppedByUserNotice) }
        )
        return (res.value, res.wasCancelled)
    }

    private func makeSubagentLoopRunner(
        prepared: PreparedSubagentExecution,
        roleSpec: SystemHarnessAgentRoleSpec
    ) -> AgentReActLoopRunner {
        AgentReActLoopRunner(
            keychainStore: keychainStore, llmClient: llmClient, decisionsClient: decisionsClient,
            toolDispatcher: prepared.subagentDispatcher, systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: kernel.promptCacheCoordinator, readCacheStore: kernel.readCacheStore,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: prepared.sessionSnapshot.rateLimitMode, maxIterations: roleSpec.maxReActIterations
        )
    }

    private struct SubagentToolResultError: Error {
        let result: AgentToolResult
    }

    private func beginAndRecordSubagentTurn(
        sessionID: UUID,
        callID: String,
        roleSpec: SystemHarnessAgentRoleSpec,
        delegationRequest: SubagentDelegationRequest,
        formattedBrief: String
    ) async -> Result<UUID, SubagentToolResultError> {
        let targetAgent = roleSpec.actorTag
        do {
            _ = try await kernel.beginAgentTurnExecution(sessionID: sessionID, actorTag: targetAgent)
        } catch {
            let busyMsg = "\(Tokens.subagentBusyPrefix)\(targetAgent.bracketedBadge) \(roleSpec.displayName)\(Tokens.subagentBusySuffix)"
            return .failure(SubagentToolResultError(result: AgentToolResult(
                toolCallID: callID, toolName: AgentToolTokens.delegateSubagentToolName,
                content: busyMsg, isError: true
            )))
        }
        do {
            let (_, recordedPromptID) = try await kernel.recordSubagentDelegationStart(
                sessionID: sessionID,
                request: delegationRequest,
                formattedPrompt: formattedBrief
            )
            return .success(recordedPromptID)
        } catch {
            await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: targetAgent)
            return .failure(SubagentToolResultError(result: AgentToolResult(
                toolCallID: callID, toolName: AgentToolTokens.delegateSubagentToolName,
                content: error.localizedDescription, isError: true
            )))
        }
    }

    private struct SubagentToolContextInput {
        let roleSpec: SystemHarnessAgentRoleSpec
        let delegationRequest: SubagentDelegationRequest
        let parentContext: AgentToolExecutionContext
        let subagentAuthority: WorkspaceAuthority
        let liveGraph: ContextGraphSnapshot
        let resolvedSeedNodes: [String]
        let allowedReadOnlySkillDirectoryPaths: [String]
    }

    private func buildSubagentToolContext(
        _ input: SubagentToolContextInput
    ) -> AgentToolExecutionContext {
        let roleSpec = input.roleSpec
        let delegationRequest = input.delegationRequest
        let parentContext = input.parentContext
        let subagentAuthority = input.subagentAuthority
        let liveGraph = input.liveGraph
        let resolvedSeedNodes = input.resolvedSeedNodes
        let allowedReadOnlySkillDirectoryPaths = input.allowedReadOnlySkillDirectoryPaths
        let targetAgent = roleSpec.actorTag
        let sessionID = parentContext.sessionID
        let scopedNodes = workingContextTracker.scopedNodeIDs(
            sessionID: sessionID, actorTag: targetAgent, additionalNodeIDs: resolvedSeedNodes, resetContext: false
        )
        return AgentToolExecutionContext(
            sessionID: sessionID, actorTag: targetAgent, workspaceAuthority: subagentAuthority,
            allowedReadOnlySkillDirectoryPaths: allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: parentContext.activeHookTileIDs, customHooks: parentContext.customHooks,
            contextGraphSnapshot: liveGraph, contextGraphMode: parentContext.contextGraphMode,
            activeModuleKind: .execution, isExecutionModuleActive: true, scopedContextNodeIDs: scopedNodes,
            maxScopedContextDepth: roleSpec.maxContextGraphDepth,
            localPermissionMode: parentContext.localPermissionMode,
            blocksMutatingTools: parentContext.blocksMutatingTools,
            userGoalSummary: delegationRequest.objective
        )
    }
}

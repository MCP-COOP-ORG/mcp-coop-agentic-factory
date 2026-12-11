// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentTurnEnvironmentBuilder.swift
// ROLE: Сборка изолированного окружения выполнения хода дочернего агента (промпт, MCP, AgentToolExecutionContext и AgentToolDispatcher).
// BOUNDARIES: Nonisolated Sendable-сервис; запрещены зависимости от SwiftUI, @MainActor и прямой мутирующий доступ к диску.
// CONTEXT: Выделен по SRP из SubagentOrchestrationService для подготовки рекурсивного диспетчера инструментов и контекста экземпляра агента.

package import Domain
package import EngineSandbox
import CommonFoundation
import Foundation
import SystemHarness

/// Подготовленное изолированное окружение исполнения одного раунда дочернего агента.
struct PreparedSubagentExecution: Sendable {
    let sessionSnapshot: SubagentRuntimeSessionSnapshot
    let subagentAuthority: WorkspaceAuthority
    let liveGraph: ContextGraphSnapshot
    let mcpDisclosure: MCPProgressiveDisclosureResult
    let promptOutput: HarnessSystemPromptOutput
    let subagentToolContext: AgentToolExecutionContext
    let subagentDispatcher: AgentToolDispatcher
    let chatMessages: [LLMChatMessage]
}

/// Входные параметры сборки изолированного окружения хода дочернего агента.
struct SubagentTurnPreparationRequest: Sendable {
    let targetAgent: AgentInstanceID
    let roleSpec: SystemHarnessAgentRoleSpec
    let delegationRequest: AgentDelegationSpec
    let effectiveAuthority: WorkspaceAuthority
    let formattedBrief: String
    let parentContext: AgentToolExecutionContext
    let turnSequence: Int
    let publishedHandoffBox: MutexBox<HandoffEnvelope?>
    let recipientAgentIDOverride: AgentInstanceID?
}

/// Построитель изолированного окружения хода дочернего экземпляра агента в рекурсивном дереве сессии.
struct SubagentTurnEnvironmentBuilder: Sendable {
    let kernel: AgentKernel
    let hookDispatcher: any AgentHookDispatching
    let systemHarnessProvider: any SystemHarnessProviding
    let promptBuilder: HarnessSystemPromptBuilder
    let mcpSessionPool: any MCPSessionPooling
    let mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    let workingContextTracker: SubagentWorkingContextTracker
    let agentTreeRegistry: SessionAgentTreeRegistry
    let disjointPathGuard: DisjointPathOwnershipGuard
    let uiBridge: SubagentRuntimeUIBridge
    let permissionGate: any CommandPermissionGating?
    let egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
    let browserSessionRegistry: BrowserSessionRegistry?

    func build(
        _ request: SubagentTurnPreparationRequest,
        recursiveOrchestrator: any SubagentOrchestrating
    ) async -> PreparedSubagentExecution {
        let targetAgent = request.targetAgent
        let roleSpec = request.roleSpec
        let sessionID = request.parentContext.sessionID
        let liveGraph = request.parentContext.contextGraphMode.isEnabled
            ? request.parentContext.contextGraphSnapshot
            : .empty
        let resolvedSeedNodes = request.delegationRequest.targetContextNodeIDs.map { raw in
            liveGraph.resolveNode(matching: raw)?.id ?? raw
        }
        _ = workingContextTracker.recordDelegationStarted(
            sessionID: sessionID,
            request: request.delegationRequest,
            resolvedRecommendedNodeIDs: resolvedSeedNodes,
            estimatedInitialTokens: HarnessTokens.estimateTokens(for: request.formattedBrief)
        )

        let sessionSnapshot = await uiBridge.readSessionSnapshot(targetAgent)
        let (mcpDisclosure, promptOutput) = compilePromptAndMCP(
            sessionSnapshot: sessionSnapshot,
            roleSpec: roleSpec,
            liveGraph: liveGraph,
            contextGraphMode: request.parentContext.contextGraphMode
        )
        let rawScopedNodes = workingContextTracker.scopedNodeIDs(
            sessionID: sessionID,
            actorTag: targetAgent,
            additionalNodeIDs: resolvedSeedNodes,
            resetContext: false
        )
        let scopedNodes = Self.effectiveScopedNodeIDs(
            for: rawScopedNodes,
            steeringScope: request.parentContext.steeringScope,
            in: liveGraph
        )
        let subagentToolContext = makeChildToolContext(
            request: request,
            liveGraph: liveGraph,
            scopedNodes: scopedNodes,
            allowedReadOnlySkillDirectoryPaths: promptOutput.allowedReadOnlySkillDirectoryPaths
        )
        let chatMessages = await loadInitialChatMessages(request: request, liveGraph: liveGraph)
        return PreparedSubagentExecution(
            sessionSnapshot: sessionSnapshot,
            subagentAuthority: request.effectiveAuthority,
            liveGraph: liveGraph,
            mcpDisclosure: mcpDisclosure,
            promptOutput: promptOutput,
            subagentToolContext: subagentToolContext,
            subagentDispatcher: makeChildToolDispatcher(request: request, recursiveOrchestrator: recursiveOrchestrator),
            chatMessages: chatMessages
        )
    }

    private func loadInitialChatMessages(
        request: SubagentTurnPreparationRequest,
        liveGraph: ContextGraphSnapshot
    ) async -> [LLMChatMessage] {
        let loadedMessages = await (try? kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: request.parentContext.sessionID,
            actorTag: request.targetAgent,
            artifactStore: kernel.artifactStore
        )) ?? []
        guard loadedMessages.isEmpty else {
            return loadedMessages
        }
        let initialBrief = Self.effectiveBrief(
            request.formattedBrief,
            steeringScope: request.parentContext.steeringScope,
            in: liveGraph
        )
        return [LLMChatMessage(role: .user, content: initialBrief)]
    }

    private func compilePromptAndMCP(
        sessionSnapshot: SubagentRuntimeSessionSnapshot,
        roleSpec: SystemHarnessAgentRoleSpec,
        liveGraph: ContextGraphSnapshot,
        contextGraphMode: AgentContextGraphMode
    ) -> (MCPProgressiveDisclosureResult, HarnessSystemPromptOutput) {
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
            ) : .empty
        let promptOutput = promptBuilder.build(
            manifest: sessionSnapshot.manifest,
            harnessCatalog: sessionSnapshot.harnessCatalog,
            disabledHarnessIDs: sessionSnapshot.disabledHarnessIDs,
            includeToolGuidelines: true,
            contextGraph: liveGraph,
            contextGraphMode: contextGraphMode,
            moduleKind: .execution,
            engineeringMode: .loop,
            mcpLazyToolsXMLSection: mcpDisclosure.availableToolsXML
        )
        return (mcpDisclosure, promptOutput)
    }

    private func makeChildToolContext(
        request: SubagentTurnPreparationRequest,
        liveGraph: ContextGraphSnapshot,
        scopedNodes: Set<String>,
        allowedReadOnlySkillDirectoryPaths: [String]
    ) -> AgentToolExecutionContext {
        AgentToolExecutionContext(
            sessionID: request.parentContext.sessionID,
            actorTag: request.targetAgent,
            workspaceAuthority: request.effectiveAuthority,
            allowedReadOnlySkillDirectoryPaths: allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: request.parentContext.activeHookTileIDs,
            customHooks: request.parentContext.customHooks,
            contextGraphSnapshot: liveGraph,
            contextGraphMode: request.parentContext.contextGraphMode,
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            scopedContextNodeIDs: scopedNodes,
            maxScopedContextDepth: request.roleSpec.maxContextGraphDepth,
            localPermissionMode: request.parentContext.localPermissionMode,
            blocksMutatingTools: request.parentContext.blocksMutatingTools,
            userGoalSummary: request.delegationRequest.objective,
            steeringScope: request.parentContext.steeringScope
        )
    }

    static func effectiveScopedNodeIDs(
        for childScopedNodes: Set<String>,
        steeringScope: ContextSteeringScope?,
        in snapshot: ContextGraphSnapshot
    ) -> Set<String> {
        guard let steeringScope, !steeringScope.isEmpty else {
            return childScopedNodes
        }
        let frozenIDs = steeringScope.resolvedFrozenNodeIDs(in: snapshot)
        let allowedIDs = steeringScope.resolvedScopedContextNodeIDs(in: snapshot)
        return childScopedNodes.filter { rawNodeID in
            let canonicalID = snapshot.resolveNode(matching: rawNodeID)?.id ?? rawNodeID
            guard !frozenIDs.contains(canonicalID) else {
                return false
            }
            if let allowedIDs, !snapshot.isEmpty {
                return allowedIDs.contains(canonicalID)
            }
            return true
        }
    }

    private static func effectiveBrief(
        _ brief: String,
        steeringScope: ContextSteeringScope?,
        in snapshot: ContextGraphSnapshot
    ) -> String {
        guard let steeringXML = steeringScope?.renderTailXML(in: snapshot) else {
            return brief
        }
        return "\(brief)\(AgentToolTokens.paragraphSeparator)\(steeringXML)"
    }

    private func makeChildToolDispatcher(
        request: SubagentTurnPreparationRequest,
        recursiveOrchestrator: any SubagentOrchestrating
    ) -> AgentToolDispatcher {
        let roleSpec = request.roleSpec
        let subagentMCPExecutor = MCPToolCallExecutor(
            sessionPool: mcpSessionPool,
            disclosureCompiler: mcpDisclosureCompiler,
            mcpAccessPolicy: roleSpec.mcpAccessPolicy
        )
        let handoffHooks = makeCompleteHandoffHooks(request: request)
        let buildGate = ParallelAuthorBuildGate { [disjointPathGuard] sessionID in
            disjointPathGuard.activeWriteAgentCount(in: sessionID)
        }
        let childOrchestrator: any SubagentOrchestrating? = roleSpec.allowedToolKinds
            .contains(.delegateSubagent) ? recursiveOrchestrator : nil

        return AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: subagentMCPExecutor,
            subagentOrchestrator: childOrchestrator,
            systemHarnessProvider: systemHarnessProvider,
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            browserSessionRegistry: browserSessionRegistry,
            squadOptions: SquadToolDispatcherOptions(
                handoffBlackboard: kernel.handoffBlackboard,
                eventBus: kernel.eventBus,
                completeHandoffHooks: handoffHooks,
                parallelAuthorBuildGate: buildGate,
                disjointPathGuard: disjointPathGuard
            ),
            allowedToolKinds: Set(roleSpec.allowedToolKinds),
            readCacheStore: kernel.readCacheStore,
            onContextNodeQueried: { [eventBus = kernel.eventBus] sessionID, actorTag, nodeID in
                eventBus.publishContextQueryPulse(
                    ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: actorTag, nodeID: nodeID)
                )
            }
        )
    }

    private func makeCompleteHandoffHooks(
        request: SubagentTurnPreparationRequest
    ) -> CompleteHandoffToolHooks {
        let recipientOverride = request.recipientAgentIDOverride
        let handoffBox = request.publishedHandoffBox
        let turnSequence = request.turnSequence
        return CompleteHandoffToolHooks(
            resolveRecipientAgentID: { [agentTreeRegistry] sessionID, authorID in
                recipientOverride ?? agentTreeRegistry.parentAgentID(sessionID: sessionID, of: authorID)
            },
            resolveModifiedPaths: { [workingContextTracker] sessionID, authorID in
                workingContextTracker.workingContextSnapshot(sessionID: sessionID, actorTag: authorID)
                    .touchedFiles
                    .filter(\.wasModified)
                    .map(\.relativePath)
            },
            resolveTurnSequence: { _ in turnSequence },
            recordSessionEvent: { [kernel] event in
                _ = try? await kernel.recordSquadLifecycleEvent(
                    sessionID: event.sessionID,
                    actorTag: event.actorTag,
                    payload: event.payload
                )
            },
            onEnvelopePublished: { [agentTreeRegistry] envelope in
                handoffBox.withLock { $0 = envelope }
                agentTreeRegistry.recordOutboundHandoff(
                    sessionID: envelope.sessionID,
                    authorAgentID: envelope.authorAgentID,
                    handoffID: envelope.id
                )
            }
        )
    }
}

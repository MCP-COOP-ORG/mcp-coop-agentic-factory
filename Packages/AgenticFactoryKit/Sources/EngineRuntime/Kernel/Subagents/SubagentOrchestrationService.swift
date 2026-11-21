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

    // swiftlint:disable:next function_parameter_count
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
            callID: callID, roleSpec: roleSpec, delegationRequest: delegationRequest, formattedBrief: formattedBrief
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
        await uiBridge.onSubagentStateUpdated()
        await uiBridge.onTelemetryUpdated(activeRunningTurn)

        let (outcome, wasCancelled) = await runSubagentLoop(
            prepared: prepared, roleSpec: roleSpec, objective: objective, promptEventID: promptEventID,
            turnResponseEventID: turnResponseEventID, activeRunningTurn: activeRunningTurn, sessionID: sessionID
        )

        await kernel.endAgentTurnExecution(targetAgent)
        await uiBridge.onTelemetryUpdated(nil)

        return await finalizeSubagentTurn(
            callID: callID, sessionID: sessionID, roleSpec: roleSpec,
            turnResponseEventID: turnResponseEventID, outcome: outcome, wasCancelled: wasCancelled
        )
    }
}

private struct PreparedSubagentExecution {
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
            roleSpec: roleSpec,
            delegationRequest: delegationRequest,
            parentContext: parentContext,
            subagentAuthority: subagentAuthority,
            liveGraph: liveGraph,
            resolvedSeedNodes: resolvedSeedNodes,
            allowedReadOnlySkillDirectoryPaths: promptOutput.allowedReadOnlySkillDirectoryPaths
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

    // swiftlint:disable:next function_parameter_count
    private func runSubagentLoop(
        prepared: PreparedSubagentExecution,
        roleSpec: SystemHarnessAgentRoleSpec,
        objective: String,
        promptEventID: UUID,
        turnResponseEventID: UUID,
        activeRunningTurn: AgentTelemetryTurnSummary,
        sessionID: UUID
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let targetAgent = roleSpec.actorTag
        let runtimeKernel = kernel
        let tracker = workingContextTracker
        let bridge = uiBridge
        let registry = cancellationRegistry
        let loopRunner = makeSubagentLoopRunner(prepared: prepared, roleSpec: roleSpec)
        let onTelemetry = makeSubagentTelemetryHandler(
            prepared: prepared, targetAgent: targetAgent, objective: objective,
            promptEventID: promptEventID, activeRunningTurn: activeRunningTurn, sessionID: sessionID
        )
        let checkpoints = makeSubagentCheckpointHandlers(
            targetAgent: targetAgent, sessionID: sessionID, turnResponseEventID: turnResponseEventID
        )
        let streamHandlers = makeSubagentStreamHandlers(targetAgent: targetAgent, sessionID: sessionID)
        let res = await cancellationRegistry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: targetAgent,
            operation: {
                await loopRunner.run(
                    actorTag: targetAgent, initialMessages: prepared.chatMessages,
                    systemPrompt: prepared.promptOutput.systemPrompt.trimmedNonEmpty,
                    thinkingChain: prepared.sessionSnapshot.executionChain,
                    executionChain: prepared.sessionSnapshot.executionChain,
                    decisionChain: prepared.sessionSnapshot.decisionChain,
                    toolContext: prepared.subagentToolContext,
                    mcpToolsByModule: [
                        .thinking: prepared.mcpDisclosure.tools,
                        .execution: prepared.mcpDisclosure.tools
                    ],
                    onActiveModuleChanged: { await bridge.onActiveModuleChanged(targetAgent, $0) },
                    onChunkEmitted: streamHandlers.onChunk,
                    onPartialStepReset: streamHandlers.onPartialReset,
                    onLogEmitted: { try? await runtimeKernel.emitRuntimeLog($0) },
                    onStepStarted: streamHandlers.onStepStarted,
                    onStepCompleted: streamHandlers.onStepCompleted,
                    onCaptureFileCheckpoint: checkpoints.onCaptureFileCheckpoint,
                    onTurnCheckpointUpdated: checkpoints.onTurnCheckpointUpdated,
                    onStepTelemetryEmitted: onTelemetry,
                    onWorkspaceToolCompleted: { completedCall, completedResult in
                        guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                        _ = tracker.recordToolCallCompleted(
                            sessionID: sessionID, actorTag: targetAgent, call: completedCall,
                            result: completedResult, workspaceRootURL: prepared.subagentAuthority.rootDirectoryURL,
                            contextGraph: prepared.liveGraph
                        )
                        await bridge.onSubagentStateUpdated()
                    }
                )
            },
            onCancelledFallback: { .failed(errorMessage: AgentToolTokens.subagentStoppedByUserNotice) }
        )
        return (res.value, res.wasCancelled)
    }

    private struct SubagentStreamHandlers {
        let onChunk: @Sendable (String) async -> Void
        let onPartialReset: @Sendable () async -> Void
        let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void
        let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void
    }

    private func makeSubagentStreamHandlers(
        targetAgent: AgentActorTag,
        sessionID: UUID
    ) -> SubagentStreamHandlers {
        let bridge = uiBridge
        let registry = cancellationRegistry
        let onChunk: @Sendable (String) async -> Void = { chunk in
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStreamingChunk(targetAgent, chunk)
        }
        let onPartialReset: @Sendable () async -> Void = {
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStreamingPartialReset(targetAgent)
        }
        let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void = { step in
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStepStarted(targetAgent, step)
        }
        let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void = { step in
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStepCompleted(targetAgent, step)
        }
        return SubagentStreamHandlers(
            onChunk: onChunk,
            onPartialReset: onPartialReset,
            onStepStarted: onStepStarted,
            onStepCompleted: onStepCompleted
        )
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
        callID: String,
        roleSpec: SystemHarnessAgentRoleSpec,
        delegationRequest: SubagentDelegationRequest,
        formattedBrief: String
    ) async -> Result<UUID, SubagentToolResultError> {
        let targetAgent = roleSpec.actorTag
        do {
            _ = try await kernel.beginAgentTurnExecution(targetAgent)
        } catch {
            let busyMsg = "\(Tokens.subagentBusyPrefix)\(targetAgent.bracketedBadge) \(roleSpec.displayName)\(Tokens.subagentBusySuffix)"
            return .failure(SubagentToolResultError(result: AgentToolResult(
                toolCallID: callID, toolName: AgentToolTokens.delegateSubagentToolName,
                content: busyMsg, isError: true
            )))
        }
        do {
            let (_, recordedPromptID) = try await kernel.recordSubagentDelegationStart(
                request: delegationRequest, formattedPrompt: formattedBrief
            )
            return .success(recordedPromptID)
        } catch {
            await kernel.endAgentTurnExecution(targetAgent)
            return .failure(SubagentToolResultError(result: AgentToolResult(
                toolCallID: callID, toolName: AgentToolTokens.delegateSubagentToolName,
                content: error.localizedDescription, isError: true
            )))
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func buildSubagentToolContext(
        roleSpec: SystemHarnessAgentRoleSpec,
        delegationRequest: SubagentDelegationRequest,
        parentContext: AgentToolExecutionContext,
        subagentAuthority: WorkspaceAuthority,
        liveGraph: ContextGraphSnapshot,
        resolvedSeedNodes: [String],
        allowedReadOnlySkillDirectoryPaths: [String]
    ) -> AgentToolExecutionContext {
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

    private func makeSubagentCheckpointHandlers(
        targetAgent: AgentActorTag,
        sessionID: UUID,
        turnResponseEventID: UUID
    ) -> (
        onCaptureFileCheckpoint: @Sendable (String) async -> Void,
        onTurnCheckpointUpdated: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void
    ) {
        let runtimeKernel = kernel
        let registry = cancellationRegistry
        let onCapture: @Sendable (String) async -> Void = { relativePath in
            guard let parentEventID = await runtimeKernel.lastSubmittedUserPromptEventID else { return }
            try? await runtimeKernel.captureFileCheckpointIfNeeded(
                forTurnUserEventID: parentEventID, relativePath: relativePath
            )
        }
        let onTurnUpdate: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async
            -> Void = { partial, steps, durationMs, hasChanges in
                guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                try? await runtimeKernel.recordAgentResponse(
                    partial, eventID: turnResponseEventID, steps: steps,
                    totalDurationMilliseconds: durationMs, hasFileChangesInTurn: hasChanges,
                    actorTag: targetAgent
                )
            }
        return (onCapture, onTurnUpdate)
    }

    private func makeSubagentTelemetryHandler(
        prepared: PreparedSubagentExecution,
        targetAgent: AgentActorTag,
        objective: String,
        promptEventID: UUID,
        activeRunningTurn: AgentTelemetryTurnSummary,
        sessionID: UUID
    ) -> @Sendable (CognitiveStepTelemetryReport) async -> Void {
        let runtimeKernel = kernel
        let tracker = workingContextTracker
        let bridge = uiBridge
        let registry = cancellationRegistry
        let stepCounter = NonisolatedStepIndexCounter()
        let snapshot = prepared.sessionSnapshot
        return { report in
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            let record = AgentTelemetryStepRecord(
                projectID: snapshot.projectID, projectName: snapshot.projectName,
                sessionID: sessionID, turnID: promptEventID, turnIndex: snapshot.nextTurnIndex,
                promptPreview: objective, stepIndex: stepCounter.next(), agentActor: targetAgent,
                engineeringMode: .loop, moduleKind: report.moduleKind == .decision ? .decision : .execution,
                providerKind: report.providerKind, modelID: report.modelID, modelDisplayName: report.modelDisplayName,
                usage: report.usage, systemPromptTokens: report.systemPromptTokens,
                declaredToolCount: report.declaredToolCount, toolCallsEmittedCount: report.toolCallsEmittedCount,
                ttftMilliseconds: report.ttftMilliseconds, durationMilliseconds: report.durationMilliseconds,
                finishStatus: report.finishStatus, cacheAnalytics: report.cacheAnalytics,
                toolExecutionDurationMilliseconds: report.toolExecutionDurationMilliseconds,
                toolFailuresCount: report.toolFailuresCount, wasFailoverAttempt: report.wasFailoverAttempt
            )
            try? await runtimeKernel.recordTelemetryStep(record)
            _ = tracker.recordStepWindowTokens(
                sessionID: sessionID, actorTag: targetAgent, totalWindowTokens: report.usage.totalTokens
            )
            await bridge.onSubagentStateUpdated()
            await bridge.onTelemetryUpdated(activeRunningTurn)
        }
    }
}

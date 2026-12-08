// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService.swift
// ROLE: Рекурсивный оркестратор дерева агентов с Pass-by-Pointer #H-N, DisjointPathOwnershipGuard, Author⇄Verifier и SquadStallWatchdog.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI и AppStrings; взаимодействие с UI строго через AgentEventBus и SubagentRuntimeUIBridge.
// CONTEXT: Исполняет делегированные задачи экземпляров агентов любой глубины (<= maxDelegationDepth) с тёплым Standby и защитой воркспейса.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation
import SystemHarness

/// Сервис оркестрации автономного `Loop`-цикла экземпляров агентов в едином рекурсивном дереве сессии.
package final class SubagentOrchestrationService: SubagentOrchestrating, Sendable {
    enum Tokens {
        static let coordinatorRejectedPrefix = "Cannot delegate child task to root coordinator. Available specialist roles: "
        static let unknownSubagentPrefix = "Unknown role blueprint identifier '"
        static let unknownSubagentInfix = "'. Available specialist roles: "
        static let subagentBusyPrefix = "Agent "
        static let subagentBusySuffix = " is already executing a turn. Wait for completion or target another agent_id."
        static let rolePairOpen = " ("
        static let rolePairClose = ")"
    }

    let kernel: AgentKernel
    let keychainStore: any LLMKeychainStoring
    let llmClient: any LLMStreamingClientProtocol
    let decisionsClient: any LLMDecisionsClientProtocol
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

    package let agentTreeRegistry: SessionAgentTreeRegistry
    package let disjointPathGuard: DisjointPathOwnershipGuard
    package let stallWatchdog: SquadStallWatchdog
    let maxVerificationRounds: Int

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
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        agentTreeRegistry: SessionAgentTreeRegistry? = nil,
        disjointPathGuard: DisjointPathOwnershipGuard? = nil,
        stallWatchdog: SquadStallWatchdog? = nil,
        maxVerificationRounds: Int = SquadOrchestrationTokens.defaultMaxVerificationRounds,
        maxDelegationDepthOverride: Int? = nil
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

        let resolvedTree = agentTreeRegistry ?? SessionAgentTreeRegistry(
            systemHarnessProvider: systemHarnessProvider,
            maxDelegationDepthOverride: maxDelegationDepthOverride
        )
        self.agentTreeRegistry = resolvedTree
        self.disjointPathGuard = disjointPathGuard ?? DisjointPathOwnershipGuard(
            snapshotService: kernel.workspaceSnapshotService
        )
        self.maxVerificationRounds = max(1, maxVerificationRounds)
        self.stallWatchdog = stallWatchdog ?? Self.makeDefaultWatchdog(
            kernel: kernel,
            cancellationRegistry: cancellationRegistry,
            agentTreeRegistry: resolvedTree,
            workingContextTracker: workingContextTracker
        )
    }

    package func executeDelegation(
        _ command: SubagentDelegationCommand
    ) async -> AgentToolResult {
        let sessionID = command.parentContext.sessionID
        agentTreeRegistry.ensureRootInitialized(sessionID: sessionID)

        let trimmedAgent = command.rawAgentIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let rootRoleSlug = systemHarnessProvider.defaultSessionPreset.rootRoleSlug
        guard let roleSpec = systemHarnessProvider.resolveRoleBlueprint(by: trimmedAgent),
              roleSpec.roleSlug.caseInsensitiveCompare(rootRoleSlug) != .orderedSame else {
            return makeUnknownSubagentResult(callID: command.callID, trimmedAgent: trimmedAgent)
        }

        if let rawVerifier = command.verifierAgentIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawVerifier.isEmpty {
            let outcome = await executeAuthorVerifierDelegation(
                command: command,
                authorRoleSpec: roleSpec,
                rawVerifierIdentifier: rawVerifier
            )
            return outcome.finalToolResult
        }

        let singleStep = await executeSingleAgentDelegationStep(
            command: command,
            roleSpec: roleSpec
        )
        return singleStep.toolResult
    }

    // MARK: - Исполнение одного раунда делегирования дочернему экземпляру агента

    func executeSingleAgentDelegationStep(
        command: SubagentDelegationCommand,
        roleSpec: SystemHarnessAgentRoleSpec
    ) async -> AuthorVerifierTurnStep {
        let sessionID = command.parentContext.sessionID
        let inboundOutcome = await loadInboundHandoffEnvelopes(
            sessionID: sessionID,
            handoffIDs: command.inputHandoffIDs
        )
        let inboundEnvelopes: [HandoffEnvelope]
        switch inboundOutcome {
        case let .success(envelopes):
            inboundEnvelopes = envelopes
        case let .failure(missingError):
            return AuthorVerifierTurnStep(
                toolResult: makeErrorToolResult(callID: command.callID, message: missingError.message),
                envelope: nil
            )
        }

        let explicitID = resolveExplicitTargetID(from: command)
        let allocation: ChildAgentAllocationOutcome
        do {
            allocation = try agentTreeRegistry.allocateOrWakeChild(
                ChildAgentAllocationRequest(
                    sessionID: sessionID,
                    parentAgentID: command.parentContext.actorTag,
                    roleSpec: roleSpec,
                    explicitAgentID: explicitID,
                    isolationMode: command.workspaceMode,
                    allowedRelativePaths: command.allowedRelativePaths,
                    skillParameters: command.skillParameters,
                    inboundHandoffIDs: command.inputHandoffIDs,
                    objectiveSummary: command.objective,
                    resetContext: command.resetContext
                ),
                availableRolesSummary: formatAvailableSubagentsRoster()
            )
        } catch {
            return AuthorVerifierTurnStep(
                toolResult: makeErrorToolResult(
                    callID: command.callID,
                    message: error.errorDescription ?? error.localizedDescription
                ),
                envelope: nil
            )
        }

        return await runAllocatedChildTurn(
            command: command,
            roleSpec: roleSpec,
            allocation: allocation,
            inboundEnvelopes: inboundEnvelopes
        )
    }

    private func runAllocatedChildTurn(
        command: SubagentDelegationCommand,
        roleSpec: SystemHarnessAgentRoleSpec,
        allocation: ChildAgentAllocationOutcome,
        inboundEnvelopes: [HandoffEnvelope]
    ) async -> AuthorVerifierTurnStep {
        let sessionID = command.parentContext.sessionID
        let targetAgent = allocation.descriptor.id
        let isWriteCapable = roleSpec.filesystemWriteAllowed && !command.parentContext.blocksMutatingTools

        let reservation: DisjointPathReservation
        do {
            reservation = try await disjointPathGuard.reserveWorkspace(
                DisjointPathReservationRequest(
                    sessionID: sessionID,
                    agentID: targetAgent,
                    isWriteCapable: isWriteCapable,
                    workspaceMode: command.workspaceMode,
                    allowedRelativePaths: command.allowedRelativePaths,
                    baseAuthority: command.parentContext.workspaceAuthority
                )
            )
        } catch {
            rollbackAllocationAfterGuardFailure(sessionID: sessionID, allocation: allocation)
            return AuthorVerifierTurnStep(
                toolResult: makeErrorToolResult(
                    callID: command.callID,
                    message: error.errorDescription ?? error.localizedDescription
                ),
                envelope: nil
            )
        }

        let preparedContext = await prepareAndRecordChildTurn(
            command: command,
            roleSpec: roleSpec,
            allocation: allocation,
            inboundEnvelopes: inboundEnvelopes,
            reservation: reservation
        )
        switch preparedContext {
        case let .success(turnContext):
            return await executePreparedChildLoop(turnContext)
        case let .failure(startError):
            return AuthorVerifierTurnStep(toolResult: startError.result, envelope: nil)
        }
    }

    private func prepareAndRecordChildTurn(
        command: SubagentDelegationCommand,
        roleSpec: SystemHarnessAgentRoleSpec,
        allocation: ChildAgentAllocationOutcome,
        inboundEnvelopes: [HandoffEnvelope],
        reservation: DisjointPathReservation
    ) async -> Result<PreparedChildTurnContext, ChildTurnStartError> {
        let sessionID = command.parentContext.sessionID
        let targetAgent = allocation.descriptor.id
        await emitSpawnAndRosterEvents(sessionID: sessionID, allocation: allocation)
        let effectivePaths = reservation.canonicalAllowedRelativePaths.isEmpty
            ? command.allowedRelativePaths
            : reservation.canonicalAllowedRelativePaths
        let delegationRequest = AgentDelegationSpec(
            targetAgentID: targetAgent,
            roleSlug: roleSpec.roleSlug,
            objective: command.objective,
            targetContextNodeIDs: command.targetContextNodeIDs,
            allowedRelativePaths: effectivePaths,
            inputHandoffIDs: command.inputHandoffIDs,
            workspaceMode: command.workspaceMode,
            skillParameters: command.skillParameters,
            resetContext: allocation.effectiveResetContext
        )
        let formattedBrief = Self.formatInboundBrief(
            objective: command.objective,
            allowedPaths: effectivePaths,
            targetNodes: command.targetContextNodeIDs,
            inboundEnvelopes: inboundEnvelopes,
            skillParameters: command.skillParameters
        )
        switch await beginAndRecordChildTurn(
            ChildTurnStartInput(
                sessionID: sessionID,
                callID: command.callID,
                descriptor: allocation.descriptor,
                delegationRequest: delegationRequest,
                formattedBrief: formattedBrief,
                isolatedSnapshot: reservation.isolatedSnapshot
            )
        ) {
        case let .success(recordedPromptID):
            return .success(PreparedChildTurnContext(
                command: command,
                roleSpec: roleSpec,
                descriptor: allocation.descriptor,
                delegationRequest: delegationRequest,
                reservation: reservation,
                formattedBrief: formattedBrief,
                promptEventID: recordedPromptID
            ))
        case let .failure(startError):
            await disjointPathGuard.releaseClaim(
                sessionID: sessionID,
                agentID: targetAgent,
                removeIsolatedSnapshot: reservation.isolatedSnapshot != nil
            )
            rollbackAllocationAfterGuardFailure(sessionID: sessionID, allocation: allocation)
            return .failure(startError)
        }
    }

    private func executePreparedChildLoop(
        _ turnContext: PreparedChildTurnContext
    ) async -> AuthorVerifierTurnStep {
        let sessionID = turnContext.command.parentContext.sessionID
        let targetAgent = turnContext.descriptor.id
        let publishedHandoffBox = MutexBox<HandoffEnvelope?>(nil)
        let turnSequence = await kernel.currentUserTurnSequence(sessionID: sessionID)

        let prepared = await makeTurnEnvironmentBuilder().build(
            SubagentTurnPreparationRequest(
                targetAgent: targetAgent,
                roleSpec: turnContext.roleSpec,
                delegationRequest: turnContext.delegationRequest,
                effectiveAuthority: turnContext.reservation.effectiveAuthority,
                formattedBrief: turnContext.formattedBrief,
                parentContext: turnContext.command.parentContext,
                turnSequence: turnSequence,
                publishedHandoffBox: publishedHandoffBox,
                recipientAgentIDOverride: nil
            ),
            recursiveOrchestrator: self
        )
        let turnResponseEventID = UUID()
        let activeRunningTurn = await publishChildTurnStartTelemetry(
            turnContext: turnContext,
            nextTurnIndex: prepared.sessionSnapshot.nextTurnIndex
        )
        let loopExecution = await runSubagentLoop(
            SubagentLoopInput(
                targetAgent: targetAgent,
                parentAgentID: turnContext.descriptor.parentAgentID,
                prepared: prepared,
                roleSpec: turnContext.roleSpec,
                objective: turnContext.command.objective,
                promptEventID: turnContext.promptEventID,
                turnResponseEventID: turnResponseEventID,
                activeRunningTurn: activeRunningTurn,
                sessionID: sessionID,
                turnSequence: turnSequence
            )
        )
        await disjointPathGuard.releaseClaim(sessionID: sessionID, agentID: targetAgent, removeIsolatedSnapshot: false)
        await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: targetAgent)
        await uiBridge.onTelemetryUpdated(nil)

        return await finalizeSubagentTurn(
            SubagentFinalizationInput(
                callID: turnContext.command.callID,
                sessionID: sessionID,
                targetAgent: targetAgent,
                parentAgentID: turnContext.descriptor.parentAgentID,
                roleSpec: turnContext.roleSpec,
                turnResponseEventID: turnResponseEventID,
                turnSequence: turnSequence,
                outcome: loopExecution.outcome,
                wasCancelled: loopExecution.wasCancelled,
                explicitlyPublishedEnvelope: publishedHandoffBox.value ?? loopExecution.watchdogEnvelope
            )
        )
    }

    private func publishChildTurnStartTelemetry(
        turnContext: PreparedChildTurnContext,
        nextTurnIndex: Int
    ) async -> AgentTelemetryTurnSummary {
        let targetAgent = turnContext.descriptor.id
        let activeRunningTurn = AgentTelemetryTurnSummary(
            id: turnContext.promptEventID,
            turnIndex: nextTurnIndex,
            promptPreview: turnContext.command.objective,
            agentActor: targetAgent,
            engineeringMode: .loop,
            startedAt: Date(),
            isRunning: true
        )
        await uiBridge.onStreamingStarted(targetAgent)
        await uiBridge.onActiveModuleChanged(targetAgent, .thinking)
        await uiBridge.onSubagentStateUpdated()
        await uiBridge.onTelemetryUpdated(activeRunningTurn)
        return activeRunningTurn
    }

    private func makeTurnEnvironmentBuilder() -> SubagentTurnEnvironmentBuilder {
        SubagentTurnEnvironmentBuilder(
            kernel: kernel,
            hookDispatcher: hookDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            promptBuilder: promptBuilder,
            mcpSessionPool: mcpSessionPool,
            mcpDisclosureCompiler: mcpDisclosureCompiler,
            workingContextTracker: workingContextTracker,
            agentTreeRegistry: agentTreeRegistry,
            disjointPathGuard: disjointPathGuard,
            uiBridge: uiBridge,
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            browserSessionRegistry: browserSessionRegistry
        )
    }

    // MARK: - Каскадное управление жизненным циклом поддерева (Stop / Sleep / Dismiss)

    package func stopAgent(sessionID: UUID, actorTag: AgentActorTag) async {
        await makeLifecycleController().stopSubtree(sessionID: sessionID, actorTag: actorTag)
    }

    package func sleepAgent(sessionID: UUID, actorTag: AgentActorTag) async {
        await makeLifecycleController().sleepSubtree(sessionID: sessionID, actorTag: actorTag)
    }

    @discardableResult
    package func dismissAgent(sessionID: UUID, actorTag: AgentActorTag) async -> [AgentInstanceID] {
        await makeLifecycleController().dismissSubtree(sessionID: sessionID, actorTag: actorTag)
    }

    private func makeLifecycleController() -> SquadSubtreeLifecycleController {
        SquadSubtreeLifecycleController(
            kernel: kernel,
            agentTreeRegistry: agentTreeRegistry,
            disjointPathGuard: disjointPathGuard,
            cancellationRegistry: cancellationRegistry,
            workingContextTracker: workingContextTracker,
            systemHarnessProvider: systemHarnessProvider
        )
    }

    private static func makeDefaultWatchdog(
        kernel: AgentKernel,
        cancellationRegistry: AgentTurnCancellationRegistry,
        agentTreeRegistry: SessionAgentTreeRegistry,
        workingContextTracker: SubagentWorkingContextTracker
    ) -> SquadStallWatchdog {
        SquadStallWatchdog(
            dependencies: SquadStallWatchdogDependencies(
                handoffBlackboard: kernel.handoffBlackboard,
                eventBus: kernel.eventBus,
                cancellationRegistry: cancellationRegistry,
                recordSessionEvent: { event in
                    _ = try? await kernel.recordSquadLifecycleEvent(
                        sessionID: event.sessionID,
                        actorTag: event.actorTag,
                        payload: event.payload
                    )
                },
                onAgentStalled: { sessionID, agentID, envelope in
                    agentTreeRegistry.recordOutboundHandoff(
                        sessionID: sessionID,
                        authorAgentID: agentID,
                        handoffID: envelope.id
                    )
                    _ = agentTreeRegistry.transitionLifecycleState(
                        sessionID: sessionID,
                        agentID: agentID,
                        to: .stalled
                    )
                    _ = workingContextTracker.recordDelegationFinished(
                        sessionID: sessionID,
                        actorTag: agentID,
                        finalState: .stopped
                    )
                }
            )
        )
    }
}

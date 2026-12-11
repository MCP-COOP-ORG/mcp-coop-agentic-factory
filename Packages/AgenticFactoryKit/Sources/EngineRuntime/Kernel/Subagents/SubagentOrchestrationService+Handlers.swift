// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Handlers.swift
// ROLE: Построители потоковых, чекпоинт-, телеметрических и сторожевых (Watchdog) обработчиков для автономного цикла агента.
// BOUNDARIES: Запрещены @MainActor и SwiftUI; отмена проверяется атомарно через AgentTurnCancellationRegistry, пульс идёт в SquadStallWatchdog.
// CONTEXT: Изолирует фабрики замыканий трансляции шагов, файловых чекпоинтов и телеметрии по уникальному AgentInstanceID.

import Domain
import Foundation

extension SubagentOrchestrationService {
    func makeSubagentLoopCallbacks(
        _ input: SubagentLoopInput
    ) -> AgentReActLoopRunner.LoopCallbacks {
        let targetAgent = input.targetAgent
        let sessionID = input.sessionID
        let runtimeKernel = kernel
        let bridge = uiBridge
        let watchdog = stallWatchdog
        let watchdogTarget = SquadWatchdogTarget(
            sessionID: sessionID,
            agentID: targetAgent,
            parentAgentID: input.parentAgentID,
            turnSequence: input.turnSequence
        )

        let onTelemetry = makeSubagentTelemetryHandler(input)
        let checkpoints = makeSubagentCheckpointHandlers(
            targetAgent: targetAgent,
            sessionID: sessionID,
            turnResponseEventID: input.turnResponseEventID
        )
        let streamHandlers = makeSubagentStreamHandlers(targetAgent: targetAgent, sessionID: sessionID)
        let onLog = makeSubagentLogHandler(
            sessionID: sessionID,
            watchdogTarget: watchdogTarget,
            runtimeKernel: runtimeKernel,
            watchdog: watchdog
        )
        let onToolCompleted = makeWorkspaceToolCompletedHandler(input)
        return AgentReActLoopRunner.LoopCallbacks(
            onActiveModuleChanged: { module in
                watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
                await bridge.onActiveModuleChanged(targetAgent, module)
            },
            onChunkEmitted: streamHandlers.onChunk,
            onPartialStepReset: streamHandlers.onPartialReset,
            onLogEmitted: onLog,
            onStepStarted: streamHandlers.onStepStarted,
            onStepCompleted: streamHandlers.onStepCompleted,
            onCaptureFileCheckpoint: checkpoints.onCaptureFileCheckpoint,
            onTurnCheckpointUpdated: checkpoints.onTurnCheckpointUpdated,
            onStepTelemetryEmitted: onTelemetry,
            onWorkspaceToolCompleted: onToolCompleted,
            onLessonCandidateProposed: { [eventBus = runtimeKernel.eventBus] candidate in
                eventBus.publishDomainEvent(.lessonCandidateProposed(sessionID: sessionID, candidate: candidate))
            }
        )
    }

    private func makeWorkspaceToolCompletedHandler(
        _ input: SubagentLoopInput
    ) -> @Sendable (AgentToolCall, AgentToolResult) async -> Void {
        let sessionID = input.sessionID
        let targetAgent = input.targetAgent
        let prepared = input.prepared
        let tracker = workingContextTracker
        let registry = cancellationRegistry
        let watchdog = stallWatchdog
        let bridge = uiBridge
        return { completedCall, completedResult in
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            _ = tracker.recordToolCallCompleted(
                sessionID: sessionID,
                actorTag: targetAgent,
                call: completedCall,
                result: completedResult,
                workspaceRootURL: prepared.subagentAuthority.rootDirectoryURL,
                contextGraph: prepared.liveGraph
            )
            await bridge.onSubagentStateUpdated()
        }
    }

    private func makeSubagentLogHandler(
        sessionID: UUID,
        watchdogTarget: SquadWatchdogTarget,
        runtimeKernel: AgentKernel,
        watchdog: SquadStallWatchdog
    ) -> @Sendable (AgentRuntimeLogRecord) async -> Void {
        { record in
            try? await runtimeKernel.emitRuntimeLog(record, sessionID: sessionID)
            if record.level == .error || record.level == .warning {
                _ = await watchdog.inspectErrorAndReportIfDegraded(
                    target: watchdogTarget,
                    errorMessage: record.details ?? record.message
                )
            }
        }
    }

    struct SubagentStreamHandlers {
        let onChunk: @Sendable (String) async -> Void
        let onPartialReset: @Sendable () async -> Void
        let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void
        let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void
    }

    func makeSubagentStreamHandlers(
        targetAgent: AgentActorTag,
        sessionID: UUID
    ) -> SubagentStreamHandlers {
        let bridge = uiBridge
        let registry = cancellationRegistry
        let watchdog = stallWatchdog
        let onChunk: @Sendable (String) async -> Void = { chunk in
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStreamingChunk(targetAgent, chunk)
        }
        let onPartialReset: @Sendable () async -> Void = {
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStreamingPartialReset(targetAgent)
        }
        let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void = { step in
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            await bridge.onStepStarted(targetAgent, step)
        }
        let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void = { step in
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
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

    func makeSubagentCheckpointHandlers(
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
            guard let parentEventID = await runtimeKernel.lastSubmittedUserPromptEventID(for: sessionID) else {
                return
            }
            try? await runtimeKernel.captureFileCheckpointIfNeeded(
                sessionID: sessionID,
                forTurnUserEventID: parentEventID,
                relativePath: relativePath
            )
        }
        let onTurnUpdate: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async
            -> Void = { partial, steps, durationMs, hasChanges in
                guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
                try? await runtimeKernel.recordAgentResponse(
                    partial,
                    sessionID: sessionID,
                    eventID: turnResponseEventID,
                    steps: steps,
                    totalDurationMilliseconds: durationMs,
                    hasFileChangesInTurn: hasChanges,
                    actorTag: targetAgent,
                    publishToEventBus: false
                )
            }
        return (onCapture, onTurnUpdate)
    }

    private func makeSubagentTelemetryHandler(
        _ input: SubagentLoopInput
    ) -> @Sendable (CognitiveStepTelemetryReport) async -> Void {
        let targetAgent = input.targetAgent
        let objective = input.objective
        let promptEventID = input.promptEventID
        let activeRunningTurn = input.activeRunningTurn
        let sessionID = input.sessionID
        let runtimeKernel = kernel
        let tracker = workingContextTracker
        let bridge = uiBridge
        let registry = cancellationRegistry
        let watchdog = stallWatchdog
        let stepCounter = NonisolatedStepIndexCounter()
        let snapshot = input.prepared.sessionSnapshot
        return { report in
            watchdog.recordActivity(sessionID: sessionID, agentID: targetAgent)
            guard !registry.isTurnCancelled(sessionID: sessionID, actorTag: targetAgent) else { return }
            let record = AgentTelemetryStepRecord(
                projectID: snapshot.projectID,
                projectName: snapshot.projectName,
                sessionID: sessionID,
                turnID: promptEventID,
                turnIndex: snapshot.nextTurnIndex,
                promptPreview: objective,
                stepIndex: stepCounter.next(),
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
        }
    }

    func loadInboundHandoffEnvelopes(
        sessionID: UUID,
        handoffIDs: [HandoffID]
    ) async -> Result<[HandoffEnvelope], MissingInboundHandoffError> {
        await HandoffPassByPointerService().loadInboundEnvelopes(
            sessionID: sessionID,
            handoffIDs: handoffIDs,
            blackboard: kernel.handoffBlackboard
        )
    }

    func resolveExplicitTargetID(from command: SubagentDelegationCommand) -> AgentInstanceID? {
        command.explicitAgentID ?? AgentInstanceID.parse(command.rawAgentIdentifier)
    }

    func rollbackAllocationAfterGuardFailure(
        sessionID: UUID,
        allocation: ChildAgentAllocationOutcome
    ) {
        let targetState: AgentLifecycleState = allocation.isNewlySpawned ? .dismissed : .standby
        _ = agentTreeRegistry.transitionLifecycleState(
            sessionID: sessionID,
            agentID: allocation.descriptor.id,
            to: targetState,
            clearWarmHistory: allocation.isNewlySpawned
        )
    }

    func emitSpawnAndRosterEvents(
        sessionID: UUID,
        allocation: ChildAgentAllocationOutcome
    ) async {
        if allocation.isNewlySpawned {
            _ = try? await kernel.recordSquadLifecycleEvent(
                sessionID: sessionID,
                actorTag: allocation.descriptor.id,
                payload: .agentSpawned(agent: allocation.descriptor)
            )
        }
        _ = try? await kernel.recordSquadLifecycleEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .squadPlanUpdated(roster: allocation.squadRoster)
        )
    }

    func beginAndRecordChildTurn(
        _ input: ChildTurnStartInput
    ) async -> Result<UUID, ChildTurnStartError> {
        do {
            _ = try await kernel.beginAgentTurnExecution(
                sessionID: input.sessionID,
                actorTag: input.descriptor.id
            )
            let recorded = try await kernel.recordSubagentDelegationStart(
                sessionID: input.sessionID,
                request: input.delegationRequest,
                formattedPrompt: input.formattedBrief,
                parentAgentID: input.descriptor.parentAgentID ?? .defaultRoot,
                depth: input.descriptor.depth,
                precreatedSnapshot: input.isolatedSnapshot
            )
            return .success(recorded.promptEventID)
        } catch {
            await kernel.endAgentTurnExecution(sessionID: input.sessionID, actorTag: input.descriptor.id)
            return .failure(
                ChildTurnStartError(result: makeErrorToolResult(
                    callID: input.callID,
                    message: error.localizedDescription
                ))
            )
        }
    }

    func makeUnknownSubagentResult(callID: String, trimmedAgent: String) -> AgentToolResult {
        let roster = formatAvailableSubagentsRoster()
        let rootRoleSlug = systemHarnessProvider.defaultSessionPreset.rootRoleSlug
        let message = if trimmedAgent.caseInsensitiveCompare(rootRoleSlug) == .orderedSame {
            "\(Tokens.coordinatorRejectedPrefix)\(roster)"
        } else {
            "\(Tokens.unknownSubagentPrefix)\(trimmedAgent)\(Tokens.unknownSubagentInfix)\(roster)"
        }
        return makeErrorToolResult(callID: callID, message: message)
    }

    func makeErrorToolResult(callID: String, message: String) -> AgentToolResult {
        AgentToolResult(
            toolCallID: callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: message,
            isError: true
        )
    }

    struct ChildTurnStartInput {
        let sessionID: UUID
        let callID: String
        let descriptor: AgentInstanceDescriptor
        let delegationRequest: AgentDelegationSpec
        let formattedBrief: String
        let isolatedSnapshot: IsolatedWorkspaceSnapshot?
    }

    struct ChildTurnStartError: Error {
        let result: AgentToolResult
    }

    struct PreparedChildTurnContext {
        let command: SubagentDelegationCommand
        let roleSpec: SystemHarnessAgentRoleSpec
        let descriptor: AgentInstanceDescriptor
        let delegationRequest: AgentDelegationSpec
        let reservation: DisjointPathReservation
        let formattedBrief: String
        let promptEventID: UUID
    }

    struct SubagentLoopInput {
        let targetAgent: AgentInstanceID
        let parentAgentID: AgentInstanceID?
        let prepared: PreparedSubagentExecution
        let roleSpec: SystemHarnessAgentRoleSpec
        let objective: String
        let promptEventID: UUID
        let turnResponseEventID: UUID
        let activeRunningTurn: AgentTelemetryTurnSummary
        let sessionID: UUID
        let turnSequence: Int
    }
}

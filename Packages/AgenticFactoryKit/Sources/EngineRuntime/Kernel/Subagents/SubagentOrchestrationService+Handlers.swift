// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Handlers.swift
// ROLE: Построители потоковых, чекпоинт- и телеметрических обработчиков для автономного цикла субагента.
// BOUNDARIES: Запрещены @MainActor и SwiftUI; отмена проверяется атомарно через AgentTurnCancellationRegistry.
// CONTEXT: Изолирует фабрики замыканий трансляции шагов, файловых чекпоинтов и телеметрии от основного сервиса оркестрации.

import Domain
import Foundation

extension SubagentOrchestrationService {
    func makeSubagentLoopCallbacks(
        _ input: SubagentLoopInput
    ) -> AgentReActLoopRunner.LoopCallbacks {
        let prepared = input.prepared
        let targetAgent = AgentInstanceID(roleSlug: input.roleSpec.roleSlug)
        let sessionID = input.sessionID
        let runtimeKernel = kernel
        let tracker = workingContextTracker
        let bridge = uiBridge
        let registry = cancellationRegistry
        let onTelemetry = makeSubagentTelemetryHandler(
            prepared: prepared, targetAgent: targetAgent, objective: input.objective,
            promptEventID: input.promptEventID, activeRunningTurn: input.activeRunningTurn, sessionID: sessionID
        )
        let checkpoints = makeSubagentCheckpointHandlers(
            targetAgent: targetAgent, sessionID: sessionID, turnResponseEventID: input.turnResponseEventID
        )
        let streamHandlers = makeSubagentStreamHandlers(targetAgent: targetAgent, sessionID: sessionID)
        return AgentReActLoopRunner.LoopCallbacks(
            onActiveModuleChanged: { await bridge.onActiveModuleChanged(targetAgent, $0) },
            onChunkEmitted: streamHandlers.onChunk, onPartialStepReset: streamHandlers.onPartialReset,
            onLogEmitted: { try? await runtimeKernel.emitRuntimeLog($0, sessionID: sessionID) },
            onStepStarted: streamHandlers.onStepStarted, onStepCompleted: streamHandlers.onStepCompleted,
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

    func makeSubagentTelemetryHandler(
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

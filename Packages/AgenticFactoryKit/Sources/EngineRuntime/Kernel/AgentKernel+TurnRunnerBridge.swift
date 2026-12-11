// ABOUTME: EngineRuntime/Kernel/AgentKernel+TurnRunnerBridge.swift
// ROLE: Мост между AgentKernel и раннерами ReAct/CognitiveGraph с настройкой колбэков, телеметрии и учётом изменённых файлов.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; все колбэки строго @Sendable (...) async -> Void.
// CONTEXT: Вынесенное расширение AgentKernel для запуска онлайн-раннеров в изоляции от основного координатора хода.

import Domain
import Foundation
import SystemHarness

/// Контекст зависимостей и промптов для запуска онлайн-раннера `ReAct` или `CognitiveGraph`.
struct OnlineTurnRunnerInput: Sendable {
    let request: AgentKernelOnlineTurnRequest
    let sessionID: UUID
    let turnID: UUID
    let turnIndex: Int
    let turnResponseEventID: UUID
    let chatMessages: [LLMChatMessage]
    let thinkingSystemPrompt: String?
    let decisionSystemPrompt: String?
    let executionSystemPrompt: String?
    let executionChain: [LLMModelDescriptor]
    let thinkingTools: [AgentToolDefinition]
    let executionTools: [AgentToolDefinition]
    let toolContext: AgentToolExecutionContext
    let readOnlyMCPNames: Set<String>
    let runningTurn: AgentTelemetryTurnSummary
    let toolDispatcher: any AgentToolDispatching
    let keychainStore: any LLMKeychainStoring
    let llmClient: any LLMStreamingClientProtocol
    let decisionsClient: any LLMDecisionsClientProtocol
    let cancellationRegistry: AgentTurnCancellationRegistry
    let callbacks: AgentKernelTurnCallbacks
}

struct SucceededTurnPayload {
    let response: String
    let modifiedPaths: [String]
    let steps: [ConversationAgentStepItem]
    let duration: Int
    let segmentRecorder: TurnTimelineSegmentRecorder?
}

private struct OnlineRunnerCallbacksBundle: Sendable {
    let onLog: @Sendable (AgentRuntimeLogRecord) async -> Void
    let onFileCheckpoint: @Sendable (String) async -> Void
    let onTurnCheckpoint: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void
    let onTelemetry: @Sendable (CognitiveStepTelemetryReport) async -> Void
}

extension AgentKernel {
    func runOnlineRunner(input: OnlineTurnRunnerInput) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let runnerCallbacks = makeOnlineRunnerCallbacks(input: input)
        switch input.request.engineeringMode {
        case .loop:
            return await runReActLoopRunner(input: input, runnerCallbacks: runnerCallbacks)
        case .graph:
            return await runCognitiveGraphRunner(input: input, runnerCallbacks: runnerCallbacks)
        }
    }

    func finalizeUnsuccessfulTurn(
        request: AgentKernelOnlineTurnRequest,
        turnID: UUID,
        outcome: AgentReActLoopOutcome,
        wasCancelled: Bool
    ) async -> AgentKernelOnlineTurnResult {
        if !wasCancelled, case let .failed(errorMessage) = outcome {
            let failRecord = AgentActivityLogger().makeTurnFailedRecord(
                actorTag: request.actorTag,
                turnID: turnID,
                technicalReason: errorMessage
            )
            try? await emitRuntimeLog(failRecord, sessionID: request.sessionID)
        }
        _ = try? await dispatchStopHooks(
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            activeHookTileIDs: request.activeHookTileIDs,
            customHooks: request.customHooks
        )
        return AgentKernelOnlineTurnResult(outcome: outcome, wasCancelled: wasCancelled)
    }

    func finalizeSucceededTurn(
        request: AgentKernelOnlineTurnRequest,
        turnID: UUID,
        turnResponseEventID: UUID,
        activationStep: ConversationAgentStepItem?,
        outcome: AgentReActLoopOutcome,
        result: SucceededTurnPayload
    ) async -> AgentKernelOnlineTurnResult {
        await recordModifiedPathsForTurn(
            result.modifiedPaths,
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            steps: result.steps,
            existingChangedFiles: request.existingChangedFiles
        )
        let artifacts: [AgentArtifactItem] = await (try? extractAndRecordResponseArtifacts(
            from: result.response,
            sessionID: request.sessionID,
            actorTag: request.actorTag
        )) ?? []
        let hasPlanArtifact = artifacts.contains { $0.kind == AgentArtifactKind.plan }
        let extracted = SlashCommandOutputExtractor.extract(
            from: result.response, activeStickyMode: request.activeStickyMode,
            explicitSlashKind: request.parsedInvocation?.explicitDescriptor?.source.builtInKind,
            isPlanArtifactPresent: hasPlanArtifact
        )
        let finalSteps = activationStep.map { [$0] + result.steps } ?? result.steps
        let timelineSegments = result.segmentRecorder?.finalizedSegments(
            finalCleanedText: extracted.cleanedMarkdownText
        ) ?? []
        if extracted.cleanedMarkdownText.trimmedNonEmpty != nil || !finalSteps.isEmpty {
            try? await recordAgentResponse(
                extracted.cleanedMarkdownText,
                sessionID: request.sessionID,
                eventID: turnResponseEventID,
                steps: finalSteps,
                totalDurationMilliseconds: result.duration,
                hasFileChangesInTurn: !result.modifiedPaths.isEmpty,
                grillQuestion: extracted.grillQuestion,
                hasActionablePlan: extracted.hasActionablePlan,
                actorTag: request.actorTag,
                timelineSegments: timelineSegments
            )
        }
        await autoExitGrillModeIfCompleted(request: request, extracted: extracted)
        let completedRecord = AgentActivityLogger().makeTurnCompletedRecord(
            actorTag: request.actorTag,
            turnID: turnID,
            commandCount: result.steps.count,
            durationMilliseconds: result.duration
        )
        try? await emitRuntimeLog(completedRecord, sessionID: request.sessionID)
        _ = try? await dispatchStopHooks(
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            activeHookTileIDs: request.activeHookTileIDs,
            customHooks: request.customHooks
        )
        return AgentKernelOnlineTurnResult(
            outcome: outcome,
            wasCancelled: false,
            extractedOutput: extracted
        )
    }

    private func autoExitGrillModeIfCompleted(
        request: AgentKernelOnlineTurnRequest,
        extracted: SlashCommandExtractedOutput
    ) async {
        guard TurnRunnerBridgeService().shouldAutoExitGrillMode(request: request, extracted: extracted) else {
            return
        }
        try? await recordStickyModeChanged(nil, sessionID: request.sessionID, actorTag: request.actorTag)
    }

    func recordModifiedPathsForTurn(
        _ modifiedPaths: [String],
        sessionID: UUID,
        actorTag: AgentActorTag,
        steps: [ConversationAgentStepItem],
        existingChangedFiles: [AgentChangedFileItem]
    ) async {
        let filtered = TurnRunnerBridgeService().filterAttributedModifiedPaths(
            modifiedPaths,
            actorTag: actorTag,
            steps: steps,
            existingChangedFiles: existingChangedFiles
        )
        for item in filtered {
            try? await recordFileChange(
                sessionID: sessionID,
                directoryPath: item.directoryPath,
                fileName: item.fileName,
                kind: .modified,
                actorTag: actorTag
            )
        }
    }

    private func makeOnlineRunnerCallbacks(input: OnlineTurnRunnerInput) -> OnlineRunnerCallbacksBundle {
        let actorTag = input.request.actorTag
        let stepCounter = NonisolatedStepIndexCounter()
        let activityLogger = AgentActivityLogger()
        let turnID = input.turnID
        let turnResponseEventID = input.turnResponseEventID
        let sessionID = input.sessionID
        let request = input.request

        let onLog: @Sendable (AgentRuntimeLogRecord) async -> Void = { [self] record in
            let enriched = activityLogger.attachingTurnID(turnID, to: record)
            try? await self.emitRuntimeLog(enriched, sessionID: sessionID)
        }
        let onFileCheckpoint: @Sendable (String) async -> Void = { [self] path in
            let checkpointTurnID: UUID? = if let explicitTurnID = request.turnID {
                explicitTurnID
            } else {
                await self.lastSubmittedUserPromptEventID(for: sessionID)
            }
            guard let id = checkpointTurnID else { return }
            try? await self.captureFileCheckpointIfNeeded(
                sessionID: sessionID,
                forTurnUserEventID: id,
                relativePath: path
            )
        }
        let onTurnCheckpoint: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async
            -> Void = { [self] partial, steps, ms, changed in
                try? await self.recordAgentResponse(
                    partial,
                    sessionID: sessionID,
                    eventID: turnResponseEventID,
                    steps: steps,
                    totalDurationMilliseconds: ms,
                    hasFileChangesInTurn: changed,
                    actorTag: actorTag,
                    publishToEventBus: false
                )
            }
        let onTelemetry = makeOnlineTelemetryCallback(input: input, stepCounter: stepCounter)
        return OnlineRunnerCallbacksBundle(
            onLog: onLog,
            onFileCheckpoint: onFileCheckpoint,
            onTurnCheckpoint: onTurnCheckpoint,
            onTelemetry: onTelemetry
        )
    }

    private func makeOnlineTelemetryCallback(
        input: OnlineTurnRunnerInput,
        stepCounter: NonisolatedStepIndexCounter
    ) -> @Sendable (CognitiveStepTelemetryReport) async -> Void {
        let runningTurn = input.runningTurn
        let callbacks = input.callbacks
        let bridgeService = TurnRunnerBridgeService()
        return { [self] report in
            let record = bridgeService.makeTelemetryStepRecord(
                input: input,
                stepIndex: stepCounter.next(),
                report: report
            )
            try? await self.recordTelemetryStep(record)
            await callbacks.onTelemetryUpdated(runningTurn)
        }
    }

    private func runReActLoopRunner(
        input: OnlineTurnRunnerInput,
        runnerCallbacks: OnlineRunnerCallbacksBundle
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let actorTag = input.request.actorTag
        let dispatch = makeRunnerDispatchCallbacks(actorTag: actorTag, callbacks: input.callbacks)
        let directive = input.request.parsedInvocation?.renderedDirectiveXML
        let blocksMutating = input.request.parsedInvocation?.blocksMutatingToolsInTurn ?? false
        let multiplier = input.request.parsedInvocation?.effectiveIterationMultiplier
            ?? SlashCommandTokens.defaultStandardIterationMultiplier
        let runner = AgentReActLoopRunner(
            keychainStore: input.keychainStore, llmClient: input.llmClient, decisionsClient: input.decisionsClient,
            toolDispatcher: input.toolDispatcher, systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: promptCacheCoordinator, readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator, rateLimitMode: input.request.rateLimitMode
        )
        let res = await input.cancellationRegistry.runInterruptibleTurn(
            sessionID: input.sessionID,
            actorTag: actorTag,
            operation: {
                await runner.run(
                    actorTag: actorTag, initialMessages: input.chatMessages,
                    chains: AgentReActLoopRunner.LoopModelChains(
                        thinkingChain: input.request.thinkingChain, executionChain: input.executionChain,
                        decisionChain: input.request.decisionChain, systemPrompt: input.thinkingSystemPrompt,
                        decisionSystemPrompt: input.decisionSystemPrompt
                    ),
                    toolContext: input.toolContext,
                    mcpToolsByModule: [.thinking: input.thinkingTools, .execution: input.executionTools],
                    slashCommandDirectiveXML: directive, blocksMutatingTools: blocksMutating,
                    iterationMultiplier: multiplier, readOnlyMCPToolNames: input.readOnlyMCPNames,
                    callbacks: AgentReActLoopRunner.LoopCallbacks(
                        onActiveModuleChanged: dispatch.onActiveModuleChanged, onChunkEmitted: dispatch.onChunkEmitted,
                        onPartialStepReset: dispatch.onPartialStepReset, onLogEmitted: runnerCallbacks.onLog,
                        onStepStarted: dispatch.onStepStarted, onStepCompleted: dispatch.onStepCompleted,
                        onCaptureFileCheckpoint: runnerCallbacks.onFileCheckpoint,
                        onTurnCheckpointUpdated: runnerCallbacks.onTurnCheckpoint,
                        onStepTelemetryEmitted: runnerCallbacks.onTelemetry,
                        onLessonCandidateProposed: { [
                            eventBus = self.eventBus,
                            sessionID = input.sessionID
                        ] candidate in
                            eventBus.publishDomainEvent(.lessonCandidateProposed(
                                sessionID: sessionID,
                                candidate: candidate
                            ))
                        }
                    )
                )
            },
            onCancelledFallback: { .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice) }
        )
        return (res.value, res.wasCancelled)
    }

    private func runCognitiveGraphRunner(
        input: OnlineTurnRunnerInput,
        runnerCallbacks: OnlineRunnerCallbacksBundle
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let actorTag = input.request.actorTag
        let dispatch = makeRunnerDispatchCallbacks(actorTag: actorTag, callbacks: input.callbacks)
        let directive = input.request.parsedInvocation?.renderedDirectiveXML
        let blocksMutating = input.request.parsedInvocation?.blocksMutatingToolsInTurn ?? false
        let multiplier = input.request.parsedInvocation?.effectiveIterationMultiplier
            ?? SlashCommandTokens.defaultStandardIterationMultiplier
        let priorBranches = await (try? catalogService.loadCognitiveBranchHistories(
            sessionID: input.sessionID, actorTag: actorTag
        )) ?? [:]
        let config = makeCognitiveGraphConfig(input: input)
        let runner = AgentCognitiveGraphRunner(
            keychainStore: input.keychainStore, llmClient: input.llmClient, decisionsClient: input.decisionsClient,
            toolDispatcher: input.toolDispatcher, systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: promptCacheCoordinator, readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator, rateLimitMode: input.request.rateLimitMode
        )
        let turnCallbacks = makeCognitiveGraphTurnCallbacks(
            input: input,
            dispatch: dispatch,
            runnerCallbacks: runnerCallbacks
        )
        let res = await input.cancellationRegistry.runInterruptibleTurn(
            sessionID: input.sessionID,
            actorTag: actorTag,
            operation: {
                await runner.run(
                    actorTag: actorTag, initialThinkingMessages: input.chatMessages,
                    priorBranchHistories: priorBranches, configuration: config, toolContext: input.toolContext,
                    slashCommandDirectiveXML: directive, blocksMutatingTools: blocksMutating,
                    iterationMultiplier: multiplier, readOnlyMCPToolNames: input.readOnlyMCPNames,
                    callbacks: turnCallbacks
                )
            },
            onCancelledFallback: { .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice) }
        )
        return (res.value, res.wasCancelled)
    }

    private func makeCognitiveGraphTurnCallbacks(
        input: OnlineTurnRunnerInput,
        dispatch: RunnerDispatchCallbacks,
        runnerCallbacks: OnlineRunnerCallbacksBundle
    ) -> AgentCognitiveGraphRunner.TurnCallbacks {
        let sessionID = input.sessionID
        let actorTag = input.request.actorTag
        let bus = eventBus
        return AgentCognitiveGraphRunner.TurnCallbacks(
            onActiveModuleChanged: dispatch.onActiveModuleChanged,
            onChunkEmitted: dispatch.onChunkEmitted,
            onPartialStepReset: dispatch.onPartialStepReset,
            onLogEmitted: runnerCallbacks.onLog,
            onStepStarted: dispatch.onStepStarted,
            onStepCompleted: dispatch.onStepCompleted,
            onCaptureFileCheckpoint: runnerCallbacks.onFileCheckpoint,
            onBranchTurnRecorded: { [self] module, req, resp in
                try? await self.recordCognitiveBranchTurn(
                    sessionID: sessionID,
                    module: module,
                    requestText: req,
                    responseText: resp,
                    actorTag: actorTag
                )
            },
            onTurnCheckpointUpdated: runnerCallbacks.onTurnCheckpoint,
            onStepTelemetryEmitted: runnerCallbacks.onTelemetry,
            onLessonCandidateProposed: { candidate in
                bus.publishDomainEvent(.lessonCandidateProposed(sessionID: sessionID, candidate: candidate))
            }
        )
    }

    func bridgingTurnCallbacks(
        _ callbacks: AgentKernelTurnCallbacks,
        sessionID: UUID,
        segmentRecorder: TurnTimelineSegmentRecorder? = nil
    ) -> AgentKernelTurnCallbacks {
        TurnRunnerBridgeService().bridgingTurnCallbacks(
            callbacks,
            sessionID: sessionID,
            eventBus: eventBus,
            segmentRecorder: segmentRecorder
        )
    }

    private func makeRunnerDispatchCallbacks(
        actorTag: AgentActorTag,
        callbacks: AgentKernelTurnCallbacks
    ) -> RunnerDispatchCallbacks {
        TurnRunnerBridgeService().makeRunnerDispatchCallbacks(actorTag: actorTag, callbacks: callbacks)
    }

    private func makeCognitiveGraphConfig(input: OnlineTurnRunnerInput) -> CognitiveGraphTurnConfiguration {
        TurnRunnerBridgeService().makeCognitiveGraphConfig(input: input)
    }
}

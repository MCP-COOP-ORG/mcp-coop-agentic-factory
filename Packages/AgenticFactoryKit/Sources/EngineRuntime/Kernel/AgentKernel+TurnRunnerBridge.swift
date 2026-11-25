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
}

private struct OnlineRunnerCallbacksBundle: Sendable {
    let onLog: @Sendable (AgentRuntimeLogRecord) async -> Void
    let onFileCheckpoint: @Sendable (String) async -> Void
    let onTurnCheckpoint: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void
    let onTelemetry: @Sendable (CognitiveStepTelemetryReport) async -> Void
}

private struct RunnerDispatchCallbacks: Sendable {
    let onActiveModuleChanged: @Sendable (AgentModelModuleKind) async -> Void
    let onChunkEmitted: @Sendable (String) async -> Void
    let onPartialStepReset: @Sendable () async -> Void
    let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void
    let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void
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
                actorTag: request.actorTag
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
        guard request.actorTag == .mainAgent,
              extracted.grillQuestion == nil,
              extracted.cleanedMarkdownText.trimmedNonEmpty != nil else {
            return
        }
        let explicitKind = request.parsedInvocation?.explicitDescriptor?.source.builtInKind
        let effectiveKind: BuiltInSlashCommandKind? = switch explicitKind {
        case .plan, .grillMe:
            explicitKind
        case .goal:
            nil
        default:
            request.activeStickyMode?.commandKind
        }
        guard effectiveKind == .grillMe else { return }
        try? await recordStickyModeChanged(nil, sessionID: request.sessionID, actorTag: request.actorTag)
    }

    func recordModifiedPathsForTurn(
        _ modifiedPaths: [String],
        sessionID: UUID,
        actorTag: AgentActorTag,
        steps: [ConversationAgentStepItem],
        existingChangedFiles: [AgentChangedFileItem]
    ) async {
        for relativePath in modifiedPaths {
            let nsPath = relativePath as NSString
            let fileName = nsPath.lastPathComponent
            let attributedToSubagent = (actorTag == .mainAgent)
                && existingChangedFiles.contains { $0.relativePath == relativePath && $0.actorTag.isSubAgent }
                && !steps.contains { isWriteOrEditStep($0, relativePath: relativePath, fileName: fileName) }
            guard !attributedToSubagent else { continue }
            let dir = InspectorFileSyntaxTokens.normalizeDirectoryPath(nsPath.deletingLastPathComponent)
            try? await recordFileChange(
                sessionID: sessionID,
                directoryPath: dir,
                fileName: fileName,
                kind: .modified,
                actorTag: actorTag
            )
        }
    }

    private func isWriteOrEditStep(
        _ step: ConversationAgentStepItem,
        relativePath: String,
        fileName: String
    ) -> Bool {
        switch step.kind {
        case .tool(.writeFile), .tool(.editFile):
            step.filePath == relativePath || step.targetLabel == fileName
        default:
            false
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
        let sessionID = input.sessionID
        let turnID = input.turnID
        let turnIndex = input.turnIndex
        let request = input.request
        let runningTurn = input.runningTurn
        let callbacks = input.callbacks
        return { [self] report in
            let record = AgentTelemetryStepRecord(
                projectID: request.projectID, projectName: request.projectName, sessionID: sessionID, turnID: turnID,
                turnIndex: turnIndex, promptPreview: request.fallbackPromptText, stepIndex: stepCounter.next(),
                agentActor: report.actorTag, engineeringMode: request.engineeringMode, moduleKind: report.moduleKind,
                providerKind: report.providerKind, modelID: report.modelID, modelDisplayName: report.modelDisplayName,
                usage: report.usage, systemPromptTokens: report.systemPromptTokens,
                declaredToolCount: report.declaredToolCount,
                toolCallsEmittedCount: report.toolCallsEmittedCount, ttftMilliseconds: report.ttftMilliseconds,
                durationMilliseconds: report.durationMilliseconds, finishStatus: report.finishStatus,
                cacheAnalytics: report.cacheAnalytics,
                toolExecutionDurationMilliseconds: report.toolExecutionDurationMilliseconds,
                toolFailuresCount: report.toolFailuresCount,
                wasFailoverAttempt: report.wasFailoverAttempt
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
                        onStepTelemetryEmitted: runnerCallbacks.onTelemetry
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
        let res = await input.cancellationRegistry.runInterruptibleTurn(
            sessionID: input.sessionID,
            actorTag: actorTag,
            operation: { [self] in
                await runner.run(
                    actorTag: actorTag, initialThinkingMessages: input.chatMessages,
                    priorBranchHistories: priorBranches, configuration: config, toolContext: input.toolContext,
                    slashCommandDirectiveXML: directive, blocksMutatingTools: blocksMutating,
                    iterationMultiplier: multiplier, readOnlyMCPToolNames: input.readOnlyMCPNames,
                    callbacks: AgentCognitiveGraphRunner.TurnCallbacks(
                        onActiveModuleChanged: dispatch.onActiveModuleChanged, onChunkEmitted: dispatch.onChunkEmitted,
                        onPartialStepReset: dispatch.onPartialStepReset, onLogEmitted: runnerCallbacks.onLog,
                        onStepStarted: dispatch.onStepStarted, onStepCompleted: dispatch.onStepCompleted,
                        onCaptureFileCheckpoint: runnerCallbacks.onFileCheckpoint,
                        onBranchTurnRecorded: { module, req, resp in
                            try? await self.recordCognitiveBranchTurn(
                                sessionID: input.sessionID,
                                module: module,
                                requestText: req,
                                responseText: resp,
                                actorTag: actorTag
                            )
                        },
                        onTurnCheckpointUpdated: runnerCallbacks.onTurnCheckpoint,
                        onStepTelemetryEmitted: runnerCallbacks.onTelemetry
                    )
                )
            },
            onCancelledFallback: { .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice) }
        )
        return (res.value, res.wasCancelled)
    }

    private func makeRunnerDispatchCallbacks(
        actorTag: AgentActorTag,
        callbacks: AgentKernelTurnCallbacks
    ) -> RunnerDispatchCallbacks {
        RunnerDispatchCallbacks(
            onActiveModuleChanged: { await callbacks.onActiveModuleChanged(actorTag, $0) },
            onChunkEmitted: { await callbacks.onChunkEmitted(actorTag, $0) },
            onPartialStepReset: { await callbacks.onPartialStepReset(actorTag) },
            onStepStarted: { await callbacks.onStepStarted(actorTag, $0) },
            onStepCompleted: { await callbacks.onStepCompleted(actorTag, $0) }
        )
    }

    private func makeCognitiveGraphConfig(input: OnlineTurnRunnerInput) -> CognitiveGraphTurnConfiguration {
        CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: input.thinkingSystemPrompt,
            decisionSystemPrompt: input.decisionSystemPrompt,
            executionSystemPrompt: input.executionSystemPrompt,
            thinkingChain: input.request.thinkingChain,
            decisionChain: input.request.decisionChain,
            executionChain: input.executionChain,
            mcpThinkingTools: input.thinkingTools,
            mcpExecutionTools: input.executionTools
        )
    }
}

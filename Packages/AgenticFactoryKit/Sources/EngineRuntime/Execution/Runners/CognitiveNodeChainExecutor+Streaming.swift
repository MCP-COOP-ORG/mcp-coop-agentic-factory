// ABOUTME: EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+Streaming.swift
// ROLE: Подготовка KV-кеша шага (Контуры #1–#5) и потоковое исполнение LLM-попытки в CognitiveNodeChainExecutor.
// BOUNDARIES: Nonisolated-расширение; запрещено дублировать failover-логику LLMModelFailoverChainRunner и зависеть от SwiftUI.
// CONTEXT: Объединяет BranchPromptCacheCoordinator, CacheAwareContextCompactor и URLSessionLLMStreamingClient внутри единого потокового шага.

import Domain
import EngineSandbox
import Foundation

extension CognitiveNodeChainExecutor {
    struct PreparedStepCachingContext: Sendable {
        let effectiveSystemPrompt: String?
        let systemPromptTokens: Int
        let effectiveMessages: [LLMChatMessage]
        let cacheHints: LLMPromptCacheHints
        let estimatedInputTokens: Int
        let prefixPrep: BranchPrefixPreparationResult
        let compactionResult: ContextCompactionResult
        let resolvedProgressiveSaved: Int
        let consumedReadMetrics: (hitsCount: Int, savedTokens: Int)
    }

    struct TelemetryBuilderContext: Sendable {
        let actorTag: AgentActorTag
        let moduleKind: AgentModelModuleKind
        let systemPromptTokens: Int
        let declaredToolCount: Int
        let branchIsolatedSavedTokens: Int
        let resolvedProgressiveSaved: Int
        let consumedReadMetrics: (hitsCount: Int, savedTokens: Int)
        let prefixPrep: BranchPrefixPreparationResult
        let compactionResult: ContextCompactionResult
        let cacheHints: LLMPromptCacheHints

        func build(
            _ input: TelemetryBuildInput
        ) -> CognitiveStepTelemetryReport {
            let analytics = AgentStepCacheAnalytics(
                windowState: prefixPrep.windowState,
                cacheBustReason: input.bustReason,
                prefixHash: cacheHints.prefixSignatureHash,
                isSystemPromptPinned: prefixPrep.isSystemPromptPinned,
                branchIsolatedSavedTokens: branchIsolatedSavedTokens,
                progressiveDisclosureSavedTokens: resolvedProgressiveSaved,
                readCacheHitsCount: consumedReadMetrics.hitsCount,
                readCacheSavedTokens: consumedReadMetrics.savedTokens,
                compactionApplied: compactionResult.compactionApplied,
                compactedMessagesCount: compactionResult.compactedMessagesCount,
                compactionSavedTokens: compactionResult.savedTokens
            )
            return CognitiveStepTelemetryReport(
                actorTag: actorTag, moduleKind: moduleKind,
                providerKind: input.model.provider, modelID: input.model.modelIdentifier,
                modelDisplayName: input.model.title,
                usage: input.usage, systemPromptTokens: systemPromptTokens,
                declaredToolCount: declaredToolCount, toolCallsEmittedCount: input.callsCount,
                ttftMilliseconds: input.ttftMs, durationMilliseconds: input.durationMs,
                finishStatus: input.finishStatus, cacheAnalytics: analytics,
                wasFailoverAttempt: input.didFallback
            )
        }
    }

    struct TelemetryBuildInput {
        let model: LLMModelDescriptor
        let usage: LLMTokenUsage
        let callsCount: Int
        let ttftMs: Int
        let durationMs: Int
        let finishStatus: AgentTelemetryStepFinishStatus
        let bustReason: AgentCacheBustReason
        let didFallback: Bool
    }

    struct StreamAttemptInput {
        let attemptCtx: LLMChainAttemptContext
        let caching: PreparedStepCachingContext
        let telemetryContext: TelemetryBuilderContext
        let tools: [AgentToolDefinition]
        let priorAccumulatedResponse: String
        let emitChunksToChat: Bool
    }

    private struct StreamTextDeltaContext {
        let priorAccumulatedResponse: String
        let emitChunksToChat: Bool
        let onChunkEmitted: @Sendable (String) async -> Void
        let onStreamingCheckpoint: (@Sendable (String) async -> Void)?
    }

    private struct StreamAttemptOutput {
        let firstTokenInstant: ContinuousClock.Instant?
        let stepText: String
        let stepToolCalls: [AgentToolCall]
        let capturedUsage: LLMTokenUsage?
    }

    func prepareStepCachingContext(_ request: StepFallbackRequest) -> PreparedStepCachingContext {
        let branchKey = AgentBranchCacheKey(
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            moduleKind: request.moduleKind
        )
        let prefixPrep = promptCacheCoordinator.prepareStepPrefix(
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            moduleKind: request.moduleKind,
            candidateSystemPrompt: request.systemPrompt,
            tools: request.tools,
            contextGraph: request.contextGraph
        )
        let effectiveSystemPrompt = prefixPrep.effectiveSystemPrompt
        let systemPromptTokens = effectiveSystemPrompt.map { HarnessRuleParser.estimateTokens(for: $0) } ?? 0

        let preMaskedMessages = promptCacheCoordinator.applyExistingCompactedPassports(
            to: request.messages, branchKey: branchKey
        )
        let compactionResult = runContextCompaction(
            request: request, branchKey: branchKey,
            preMaskedMessages: preMaskedMessages, effectiveSystemPrompt: effectiveSystemPrompt,
            prefixPrep: prefixPrep
        )

        let effectiveMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            prefixPrep.contextGraphDeltaBlock, to: compactionResult.messages
        )
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: request.sessionID, actorTag: request.actorTag, moduleKind: request.moduleKind,
            systemPrompt: effectiveSystemPrompt, tools: request.tools
        )
        let consumedReadMetrics = readCacheStore.consumePendingReadMetricsAndAdvanceStep(branchKey: branchKey)
        let resolvedProgressiveSaved = request.progressiveDisclosureSavedTokens
            ?? max(0, request.contextGraph.totalMarkdownTokens - request.contextGraph.systemPromptIndexTokens)
        let estimatedInputTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: effectiveSystemPrompt, messages: effectiveMessages
        )
        return PreparedStepCachingContext(
            effectiveSystemPrompt: effectiveSystemPrompt,
            systemPromptTokens: systemPromptTokens,
            effectiveMessages: effectiveMessages,
            cacheHints: cacheHints,
            estimatedInputTokens: estimatedInputTokens,
            prefixPrep: prefixPrep,
            compactionResult: compactionResult,
            resolvedProgressiveSaved: resolvedProgressiveSaved,
            consumedReadMetrics: consumedReadMetrics
        )
    }

    private func runContextCompaction(
        request: StepFallbackRequest,
        branchKey: AgentBranchCacheKey,
        preMaskedMessages: [LLMChatMessage],
        effectiveSystemPrompt: String?,
        prefixPrep: BranchPrefixPreparationResult
    ) -> ContextCompactionResult {
        let activeModel = failoverRunner.rateLimitCoordinator.prioritizeChainForRateLimit(
            request.chain,
            estimatedInputTokens: 0,
            mode: rateLimitMode
        ).prioritizedChain.first ?? request.chain.first
        let compactionResult = CacheAwareContextCompactor.compactIfNeeded(
            messages: preMaskedMessages,
            systemPrompt: effectiveSystemPrompt,
            windowState: prefixPrep.windowState,
            shouldRunColdCacheCompaction: prefixPrep.shouldRunColdCacheCompaction,
            rateLimitMode: rateLimitMode,
            modelContextWindowTokens: activeModel?.telemetryMetadata?.contextWindowTokens
        )
        if compactionResult.compactionApplied {
            promptCacheCoordinator.rememberCompactedPassports(from: compactionResult.messages, branchKey: branchKey)
            readCacheStore.invalidateBranchOnCommandOrCompaction(
                sessionID: request.sessionID,
                actorTag: request.actorTag,
                moduleKind: request.moduleKind
            )
        }
        return compactionResult
    }

    func executeStreamAttempt(
        _ input: StreamAttemptInput,
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)?
    ) async throws -> LLMChainAttemptSuccess<(text: String, toolCalls: [AgentToolCall])> {
        guard let rawKey = try keychainStore.loadAPIKey(forModelID: input.attemptCtx.model.id),
              let apiKey = rawKey.trimmedNonEmpty else {
            throw LLMRuntimeError.missingAPIKey(modelTitle: input.attemptCtx.model.title)
        }

        let request = LLMChatRequest(
            model: input.attemptCtx.model,
            apiKey: apiKey,
            messages: input.caching.effectiveMessages,
            systemPrompt: input.caching.effectiveSystemPrompt,
            tools: input.tools,
            cacheHints: input.caching.cacheHints
        )

        let stepClock = ContinuousClock()
        var firstTokenInstant: ContinuousClock.Instant?
        var stepText = ""
        var stepToolCalls: [AgentToolCall] = []
        var capturedUsage: LLMTokenUsage?
        var lastCheckpointedLength = 0
        let deltaContext = StreamTextDeltaContext(
            priorAccumulatedResponse: input.priorAccumulatedResponse,
            emitChunksToChat: input.emitChunksToChat,
            onChunkEmitted: onChunkEmitted,
            onStreamingCheckpoint: onStreamingCheckpoint
        )

        for try await event in llmClient.streamChatEvents(request: request) {
            switch event {
            case let .textDelta(chunk):
                guard !chunk.isEmpty else { continue }
                firstTokenInstant = firstTokenInstant ?? stepClock.now
                await emitStreamTextDelta(
                    chunk: chunk,
                    stepText: &stepText,
                    lastCheckpointedLength: &lastCheckpointedLength,
                    context: deltaContext
                )
            case let .toolCall(call):
                firstTokenInstant = firstTokenInstant ?? stepClock.now
                stepToolCalls.append(call)
            case let .usage(tokenUsage):
                capturedUsage = tokenUsage
            }
        }

        return buildStreamAttemptSuccess(
            input: input,
            output: StreamAttemptOutput(
                firstTokenInstant: firstTokenInstant,
                stepText: stepText,
                stepToolCalls: stepToolCalls,
                capturedUsage: capturedUsage
            )
        )
    }

    private func emitStreamTextDelta(
        chunk: String,
        stepText: inout String,
        lastCheckpointedLength: inout Int,
        context: StreamTextDeltaContext
    ) async {
        if context.emitChunksToChat {
            if stepText.isEmpty,
               Self.needsParagraphSeparator(prior: context.priorAccumulatedResponse, addition: chunk) {
                await context.onChunkEmitted(Self.paragraphSeparator)
            }
            await context.onChunkEmitted(chunk)
        }
        stepText += chunk
        if context.emitChunksToChat, let onStreamingCheckpoint = context.onStreamingCheckpoint,
           stepText.count - lastCheckpointedLength >= SandboxTokens.streamingPersistenceCheckpointCharacterInterval {
            lastCheckpointedLength = stepText.count
            let combined = Self.combineStepTexts(prior: context.priorAccumulatedResponse, addition: stepText)
            await onStreamingCheckpoint(combined)
        }
    }

    private func buildStreamAttemptSuccess(
        input: StreamAttemptInput,
        output: StreamAttemptOutput
    ) -> LLMChainAttemptSuccess<(text: String, toolCalls: [AgentToolCall])> {
        let attemptCtx = input.attemptCtx
        let caching = input.caching
        let durationMs = attemptCtx.elapsedMilliseconds()
        let ttftMs: Int = if let firstTokenInstant = output.firstTokenInstant {
            max(
                SandboxTokens.minimumDurationMilliseconds,
                SandboxTokens.elapsedMilliseconds(from: attemptCtx.stepStartTime, to: firstTokenInstant)
            )
        } else {
            durationMs
        }

        let resolvedUsage = output.capturedUsage ?? Self.estimateFallbackUsage(
            messages: caching.effectiveMessages, systemPromptTokens: caching.systemPromptTokens,
            tools: input.tools, outputText: output.stepText, toolCalls: output.stepToolCalls
        )
        let finishStatus: AgentTelemetryStepFinishStatus = output.stepToolCalls.isEmpty ? .completed : .toolCalls
        let resolvedBustReason: AgentCacheBustReason = if attemptCtx.didFallback {
            .modelFallback
        } else if caching.compactionResult.compactionApplied, caching.prefixPrep.cacheBustReason == .none {
            .compactionApplied
        } else {
            caching.prefixPrep.cacheBustReason
        }

        let report = input.telemetryContext.build(
            TelemetryBuildInput(
                model: attemptCtx.model, usage: resolvedUsage, callsCount: output.stepToolCalls.count,
                ttftMs: ttftMs, durationMs: durationMs, finishStatus: finishStatus,
                bustReason: resolvedBustReason, didFallback: attemptCtx.didFallback
            )
        )
        return LLMChainAttemptSuccess(
            value: (text: output.stepText, toolCalls: output.stepToolCalls),
            usage: resolvedUsage,
            telemetryReport: report
        )
    }
}

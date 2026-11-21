// ABOUTME: EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+Streaming.swift
// ROLE: Подготовка KV-кеша шага (Контуры #1–#5) и потоковое исполнение LLM-попытки в CognitiveNodeChainExecutor.
// BOUNDARIES: Изолирован внутри EngineRuntime; не дублирует failover-логику LLMModelFailoverChainRunner и не зависит от UI.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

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

        // swiftlint:disable:next function_parameter_count
        func build(
            model: LLMModelDescriptor,
            usage: LLMTokenUsage,
            callsCount: Int,
            ttftMs: Int,
            durationMs: Int,
            finishStatus: AgentTelemetryStepFinishStatus,
            bustReason: AgentCacheBustReason,
            didFallback: Bool
        ) -> CognitiveStepTelemetryReport {
            let analytics = AgentStepCacheAnalytics(
                windowState: prefixPrep.windowState,
                cacheBustReason: bustReason,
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
                providerKind: model.provider, modelID: model.modelIdentifier, modelDisplayName: model.title,
                usage: usage, systemPromptTokens: systemPromptTokens,
                declaredToolCount: declaredToolCount, toolCallsEmittedCount: callsCount,
                ttftMilliseconds: ttftMs, durationMilliseconds: durationMs,
                finishStatus: finishStatus, cacheAnalytics: analytics,
                wasFailoverAttempt: didFallback
            )
        }
    }

    // swiftlint:disable:next function_parameter_count
    func prepareStepCachingContext(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        messages: [LLMChatMessage],
        systemPrompt: String?,
        tools: [AgentToolDefinition],
        contextGraph: ContextGraphSnapshot,
        progressiveDisclosureSavedTokens: Int?
    ) -> PreparedStepCachingContext {
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        let prefixPrep = promptCacheCoordinator.prepareStepPrefix(
            sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind,
            candidateSystemPrompt: systemPrompt, tools: tools, contextGraph: contextGraph
        )
        let effectiveSystemPrompt = prefixPrep.effectiveSystemPrompt
        let systemPromptTokens = effectiveSystemPrompt.map { HarnessRuleParser.estimateTokens(for: $0) } ?? 0

        let preMaskedMessages = promptCacheCoordinator.applyExistingCompactedPassports(
            to: messages, branchKey: branchKey
        )
        let compactionResult = CacheAwareContextCompactor.compactIfNeeded(
            messages: preMaskedMessages, systemPrompt: effectiveSystemPrompt,
            windowState: prefixPrep.windowState,
            shouldRunColdCacheCompaction: prefixPrep.shouldRunColdCacheCompaction,
            rateLimitMode: rateLimitMode
        )
        if compactionResult.compactionApplied {
            promptCacheCoordinator.rememberCompactedPassports(from: compactionResult.messages, branchKey: branchKey)
            readCacheStore.invalidateBranchOnCommandOrCompaction(
                sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind
            )
        }

        let effectiveMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            prefixPrep.contextGraphDeltaBlock, to: compactionResult.messages
        )
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind,
            systemPrompt: effectiveSystemPrompt, tools: tools
        )
        let consumedReadMetrics = readCacheStore.consumePendingReadMetricsAndAdvanceStep(branchKey: branchKey)
        let resolvedProgressiveSaved = progressiveDisclosureSavedTokens
            ?? max(0, contextGraph.totalMarkdownTokens - contextGraph.systemPromptIndexTokens)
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

    // swiftlint:disable:next function_parameter_count
    func executeStreamAttempt(
        attemptCtx: LLMChainAttemptContext,
        caching: PreparedStepCachingContext,
        telemetryContext: TelemetryBuilderContext,
        tools: [AgentToolDefinition],
        priorAccumulatedResponse: String,
        emitChunksToChat: Bool,
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)?
    ) async throws -> LLMChainAttemptSuccess<(text: String, toolCalls: [AgentToolCall])> {
        guard let rawKey = try keychainStore.loadAPIKey(forModelID: attemptCtx.model.id),
              let apiKey = rawKey.trimmedNonEmpty else {
            throw LLMRuntimeError.missingAPIKey(modelTitle: attemptCtx.model.title)
        }

        let request = LLMChatRequest(
            model: attemptCtx.model, apiKey: apiKey, messages: caching.effectiveMessages,
            systemPrompt: caching.effectiveSystemPrompt, tools: tools, cacheHints: caching.cacheHints
        )

        let stepClock = ContinuousClock()
        var firstTokenInstant: ContinuousClock.Instant?
        var stepText = ""
        var stepToolCalls: [AgentToolCall] = []
        var capturedUsage: LLMTokenUsage?
        var lastCheckpointedLength = 0

        for try await event in llmClient.streamChatEvents(request: request) {
            switch event {
            case let .textDelta(chunk):
                guard !chunk.isEmpty else { continue }
                firstTokenInstant = firstTokenInstant ?? stepClock.now
                await emitStreamTextDelta(
                    chunk: chunk,
                    stepText: &stepText,
                    lastCheckpointedLength: &lastCheckpointedLength,
                    priorAccumulatedResponse: priorAccumulatedResponse,
                    emitChunksToChat: emitChunksToChat,
                    onChunkEmitted: onChunkEmitted,
                    onStreamingCheckpoint: onStreamingCheckpoint
                )
            case let .toolCall(call):
                firstTokenInstant = firstTokenInstant ?? stepClock.now
                stepToolCalls.append(call)
            case let .usage(tokenUsage):
                capturedUsage = tokenUsage
            }
        }

        return buildStreamAttemptSuccess(
            attemptCtx: attemptCtx,
            caching: caching,
            telemetryContext: telemetryContext,
            tools: tools,
            firstTokenInstant: firstTokenInstant,
            stepText: stepText,
            stepToolCalls: stepToolCalls,
            capturedUsage: capturedUsage
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func emitStreamTextDelta(
        chunk: String,
        stepText: inout String,
        lastCheckpointedLength: inout Int,
        priorAccumulatedResponse: String,
        emitChunksToChat: Bool,
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)?
    ) async {
        if emitChunksToChat {
            if stepText.isEmpty, Self.needsParagraphSeparator(prior: priorAccumulatedResponse, addition: chunk) {
                await onChunkEmitted(Self.paragraphSeparator)
            }
            await onChunkEmitted(chunk)
        }
        stepText += chunk
        if emitChunksToChat, let onStreamingCheckpoint,
           stepText.count - lastCheckpointedLength >= SandboxTokens.streamingPersistenceCheckpointCharacterInterval {
            lastCheckpointedLength = stepText.count
            let combined = Self.combineStepTexts(prior: priorAccumulatedResponse, addition: stepText)
            await onStreamingCheckpoint(combined)
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func buildStreamAttemptSuccess(
        attemptCtx: LLMChainAttemptContext,
        caching: PreparedStepCachingContext,
        telemetryContext: TelemetryBuilderContext,
        tools: [AgentToolDefinition],
        firstTokenInstant: ContinuousClock.Instant?,
        stepText: String,
        stepToolCalls: [AgentToolCall],
        capturedUsage: LLMTokenUsage?
    ) -> LLMChainAttemptSuccess<(text: String, toolCalls: [AgentToolCall])> {
        let durationMs = attemptCtx.elapsedMilliseconds()
        let ttftMs: Int = if let firstTokenInstant {
            max(
                SandboxTokens.minimumDurationMilliseconds,
                SandboxTokens.elapsedMilliseconds(from: attemptCtx.stepStartTime, to: firstTokenInstant)
            )
        } else {
            durationMs
        }

        let resolvedUsage = capturedUsage ?? Self.estimateFallbackUsage(
            messages: caching.effectiveMessages, systemPromptTokens: caching.systemPromptTokens,
            tools: tools, outputText: stepText, toolCalls: stepToolCalls
        )
        let finishStatus: AgentTelemetryStepFinishStatus = stepToolCalls.isEmpty ? .completed : .toolCalls
        let resolvedBustReason: AgentCacheBustReason = if attemptCtx.didFallback {
            .modelFallback
        } else if caching.compactionResult.compactionApplied, caching.prefixPrep.cacheBustReason == .none {
            .compactionApplied
        } else {
            caching.prefixPrep.cacheBustReason
        }

        let report = telemetryContext.build(
            model: attemptCtx.model, usage: resolvedUsage, callsCount: stepToolCalls.count,
            ttftMs: ttftMs, durationMs: durationMs, finishStatus: finishStatus,
            bustReason: resolvedBustReason, didFallback: attemptCtx.didFallback
        )
        return LLMChainAttemptSuccess(
            value: (text: stepText, toolCalls: stepToolCalls),
            usage: resolvedUsage,
            telemetryReport: report
        )
    }
}

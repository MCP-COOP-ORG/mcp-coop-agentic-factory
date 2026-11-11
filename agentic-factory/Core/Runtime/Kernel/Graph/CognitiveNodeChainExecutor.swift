//
//  CognitiveNodeChainExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Единый переиспользуемый исполнитель одного шага LLM с фолбэком по цепочке моделей и атомарного шага файлового инструмента (SDD AC-1, AC-7 / SRP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Результат выполнения одного потокового обращения к цепочке моделей когнитивного узла (`[THK]`, `[DEC]`, `[EXC]`).
nonisolated public enum CognitiveSingleStepOutcome: Sendable, Equatable {
    case success(text: String, toolCalls: [AgentToolCall])
    case failure(errorMessage: String)
}

/// Атомарный отчёт телеметрии одного завершённого обращения к LLM внутри `CognitiveNodeChainExecutor` (`SDD AC-4, AC-5 / 100% DRY`).
nonisolated public struct CognitiveStepTelemetryReport: Sendable, Equatable {
    public let actorTag: AgentActorTag
    public let moduleKind: AgentModelModuleKind
    public let providerKind: String
    public let modelID: String
    public let modelDisplayName: String
    public let usage: LLMTokenUsage
    public let systemPromptTokens: Int
    public let declaredToolCount: Int
    public let toolCallsEmittedCount: Int
    public let ttftMilliseconds: Int
    public let durationMilliseconds: Int
    public let finishStatus: AgentTelemetryStepFinishStatus
    public let cacheAnalytics: AgentStepCacheAnalytics

    public init(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        providerKind: String,
        modelID: String,
        modelDisplayName: String,
        usage: LLMTokenUsage,
        systemPromptTokens: Int,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheAnalytics: AgentStepCacheAnalytics = .zero
    ) {
        self.actorTag = actorTag
        self.moduleKind = moduleKind
        self.providerKind = providerKind
        self.modelID = modelID
        self.modelDisplayName = modelDisplayName
        self.usage = usage
        self.systemPromptTokens = max(0, systemPromptTokens)
        self.declaredToolCount = max(0, declaredToolCount)
        self.toolCallsEmittedCount = max(0, toolCallsEmittedCount)
        self.ttftMilliseconds = max(0, ttftMilliseconds)
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.finishStatus = finishStatus
        self.cacheAnalytics = cacheAnalytics
    }
}

/// Единый `Sendable`-сервис выполнения потокового шага к цепочке моделей LLM с автоматическим failover
/// и атомарного исполнения файлового/терминального инструмента (`100% DRY` между `Loop` и `Graph`).
nonisolated public struct CognitiveNodeChainExecutor: Sendable {
    public static let newlineString = "\n"
    public static let paragraphSeparator = "\n\n"

    private let keychainStore: any LLMKeychainStoring
    private let llmClient: any LLMStreamingClientProtocol
    private let toolDispatcher: any AgentToolDispatching
    public let promptCacheCoordinator: BranchPromptCacheCoordinator
    public let readCacheStore: ToolOutputReadCacheStore
    public let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    public let rateLimitMode: AgentAPIRateLimitMode
    private let sleepProvider: @Sendable (Duration) async throws -> Void

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.keychainStore = keychainStore
        self.llmClient = llmClient
        self.toolDispatcher = toolDispatcher
        self.promptCacheCoordinator = promptCacheCoordinator
        self.readCacheStore = readCacheStore
        self.rateLimitCoordinator = rateLimitCoordinator
        self.rateLimitMode = rateLimitMode
        self.sleepProvider = sleepProvider
    }

    /// Выполняет одиночный потоковый запрос к цепочке моделей `chain` с автоматическим фолбэком при сетевых, квотных или ключевых ошибках (`SDD AC-7`).
    public func executeStepWithFallback(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind = .thinking,
        chain: [LLMModelDescriptor],
        messages: [LLMChatMessage],
        systemPrompt: String?,
        tools: [AgentToolDefinition],
        contextGraph: ContextGraphSnapshot = .empty,
        branchIsolatedSavedTokens: Int = 0,
        progressiveDisclosureSavedTokens: Int? = nil,
        priorAccumulatedResponse: String = "",
        canResetEntireMessageOnFailure: Bool = false,
        emitChunksToChat: Bool = true,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveSingleStepOutcome {
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)

        // 1. Контур #1: Подготовка префикса с 5-минутной заморозкой systemPrompt и расчётом <context_graph_delta>
        let prefixPrep = promptCacheCoordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: moduleKind,
            candidateSystemPrompt: systemPrompt,
            tools: tools,
            contextGraph: contextGraph
        )
        let effectiveSystemPrompt = prefixPrep.effectiveSystemPrompt
        let systemPromptTokens = effectiveSystemPrompt.map { HarnessRuleParser.estimateTokens(for: $0) } ?? 0

        // 2. Применяем ранее замаскированные паспорта этой ветки (чтобы префикс оставался неизменным на горячем окне)
        let preMaskedMessages = promptCacheCoordinator.applyExistingCompactedPassports(to: messages, branchKey: branchKey)

        // 3. Контур #5 (и Контур #1 AC-13): Маскирование старых тяжёлых tool_result на остывшем кеше, при переполнении окна (> 96K) или в экономном режиме Rate-Limit Mode (> 8K)
        let compactionResult = CacheAwareContextCompactor.compactIfNeeded(
            messages: preMaskedMessages,
            systemPrompt: effectiveSystemPrompt,
            windowState: prefixPrep.windowState,
            shouldRunColdCacheCompaction: prefixPrep.shouldRunColdCacheCompaction,
            rateLimitMode: rateLimitMode
        )
        if compactionResult.compactionApplied {
            promptCacheCoordinator.rememberCompactedPassports(from: compactionResult.messages, branchKey: branchKey)
            readCacheStore.invalidateBranchOnCommandOrCompaction(
                sessionID: sessionID,
                actorTag: actorTag,
                moduleKind: moduleKind
            )
        }

        // 4. Инъекция <context_graph_delta> в хвост последнего сообщения при горячем кеше и изменившемся графе .context/
        let effectiveMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            prefixPrep.contextGraphDeltaBlock,
            to: compactionResult.messages
        )

        // 5. Формирование Wire-хинтов кеширования (prompt_cache_key + prefixSignatureHash + cache_control)
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: moduleKind,
            systemPrompt: effectiveSystemPrompt,
            tools: tools
        )

        // 6. Извлечение накопленной экономии Контура #4 (SHA-256 Read Cache) с предыдущего шага ветки
        let consumedReadMetrics = readCacheStore.consumePendingReadMetricsAndAdvanceStep(branchKey: branchKey)
        let resolvedProgressiveSaved = progressiveDisclosureSavedTokens
            ?? max(0, contextGraph.totalMarkdownTokens - contextGraph.systemPromptIndexTokens)

        let estimatedStepInputTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: effectiveSystemPrompt,
            messages: effectiveMessages
        )
        let (prioritizedChain, rotatedFromThrottledModel) = rateLimitCoordinator.prioritizeChainForRateLimit(
            chain,
            estimatedInputTokens: estimatedStepInputTokens,
            mode: rateLimitMode
        )
        if let rotatedFromThrottledModel, let readyPrimary = prioritizedChain.first {
            await Self.emitStepLog(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                AppStrings.runtimeLLMRateLimitChainRotated(
                    throttledModel: rotatedFromThrottledModel.title,
                    readyModel: readyPrimary.title
                )
            }
        }

        for (index, model) in prioritizedChain.enumerated() {
            var cooldownRetryAttempt = 0
            while true {
                let pacingWait = rateLimitCoordinator.acquireSlotAndReserve(
                    for: model,
                    estimatedInputTokens: estimatedStepInputTokens,
                    mode: rateLimitMode
                )
                if pacingWait > .zero {
                    let waitSeconds = max(1, Int(pacingWait.components.seconds))
                    if waitSeconds >= LLMRateLimitTokens.minPacingWaitSecondsForLog {
                        await Self.emitStepLog(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                            AppStrings.runtimeLLMRateLimitPacingWait(modelTitle: model.title, seconds: waitSeconds)
                        }
                    }
                    try? await sleepProvider(pacingWait)
                }

                await Self.emitStepLog(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                    AppStrings.runtimeLLMRequestStarted(
                        modelTitle: model.title,
                        provider: model.provider,
                        modelID: model.modelIdentifier
                    )
                }

                let stepClock = ContinuousClock()
                let stepStartTime = stepClock.now
                var firstTokenInstant: ContinuousClock.Instant?

                do {
                    guard let rawKey = try keychainStore.loadAPIKey(forModelID: model.id),
                          let apiKey = rawKey.trimmedNonEmpty else {
                        throw LLMRuntimeError.missingAPIKey(modelTitle: model.title)
                    }

                    let request = LLMChatRequest(
                        model: model,
                        apiKey: apiKey,
                        messages: effectiveMessages,
                        systemPrompt: effectiveSystemPrompt,
                        tools: tools,
                        cacheHints: cacheHints
                    )

                    var stepText = ""
                    var stepToolCalls: [AgentToolCall] = []
                    var capturedUsage: LLMTokenUsage?
                    var lastCheckpointedLength = 0

                    for try await event in llmClient.streamChatEvents(request: request) {
                        switch event {
                        case let .textDelta(chunk):
                            guard !chunk.isEmpty else { continue }
                            if firstTokenInstant == nil {
                                firstTokenInstant = stepClock.now
                            }
                            if emitChunksToChat {
                                if stepText.isEmpty && Self.needsParagraphSeparator(prior: priorAccumulatedResponse, addition: chunk) {
                                    await onChunkEmitted(Self.paragraphSeparator)
                                }
                                await onChunkEmitted(chunk)
                            }
                            stepText += chunk

                            if emitChunksToChat,
                               let onStreamingCheckpoint,
                               stepText.count - lastCheckpointedLength >= SandboxTokens.streamingPersistenceCheckpointCharacterInterval {
                                lastCheckpointedLength = stepText.count
                                let combined = Self.combineStepTexts(prior: priorAccumulatedResponse, addition: stepText)
                                await onStreamingCheckpoint(combined)
                            }

                        case let .toolCall(call):
                            if firstTokenInstant == nil {
                                firstTokenInstant = stepClock.now
                            }
                            stepToolCalls.append(call)

                        case let .usage(tokenUsage):
                            capturedUsage = tokenUsage
                        }
                    }

                    let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)
                    let ttftMs: Int
                    if let firstTokenInstant {
                        ttftMs = max(1, SandboxTokens.elapsedMilliseconds(from: stepStartTime, to: firstTokenInstant))
                    } else {
                        ttftMs = durationMs
                    }

                    let resolvedUsage = capturedUsage ?? Self.estimateFallbackUsage(
                        messages: effectiveMessages,
                        systemPromptTokens: systemPromptTokens,
                        tools: tools,
                        outputText: stepText,
                        toolCalls: stepToolCalls
                    )
                    rateLimitCoordinator.recordCompletedUsage(for: model, actualTotalTokens: resolvedUsage.totalTokens)
                    let finishStatus: AgentTelemetryStepFinishStatus = stepToolCalls.isEmpty ? .completed : .toolCalls
                    let resolvedBustReason: AgentCacheBustReason = if index > 0 {
                        .modelFallback
                    } else if compactionResult.compactionApplied && prefixPrep.cacheBustReason == .none {
                        .compactionApplied
                    } else {
                        prefixPrep.cacheBustReason
                    }

                    await onStepTelemetryEmitted?(
                        Self.makeStepTelemetryReport(
                            actorTag: actorTag,
                            moduleKind: moduleKind,
                            model: model,
                            usage: resolvedUsage,
                            systemPromptTokens: systemPromptTokens,
                            declaredToolCount: tools.count,
                            toolCallsEmittedCount: stepToolCalls.count,
                            ttftMilliseconds: ttftMs,
                            durationMilliseconds: durationMs,
                            finishStatus: finishStatus,
                            prefixPrep: prefixPrep,
                            cacheBustReason: resolvedBustReason,
                            prefixSignatureHash: cacheHints.prefixSignatureHash,
                            branchIsolatedSavedTokens: branchIsolatedSavedTokens,
                            progressiveDisclosureSavedTokens: resolvedProgressiveSaved,
                            consumedReadMetrics: consumedReadMetrics,
                            compactionResult: compactionResult
                        )
                    )

                    let telemetrySummary = AgentTelemetryTokens.formatStepLogSummary(usage: resolvedUsage)
                    await Self.emitStepLog(level: .success, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                        AppStrings.runtimeLLMRequestSucceeded(modelTitle: model.title) + telemetrySummary
                    }
                    return .success(text: stepText, toolCalls: stepToolCalls)
                } catch {
                    let isCancelled = Task.isCancelled || Self.isCancellationError(error)
                    if emitChunksToChat && canResetEntireMessageOnFailure && !isCancelled {
                        await onPartialStepReset()
                    }
                    let reason = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                    let isRateLimitError: Bool = if case .rateLimitedOrQuotaExhausted = error as? LLMRuntimeError {
                        true
                    } else {
                        false
                    }
                    let canFallback = !isCancelled && ((error as? LLMRuntimeError)?.shouldTriggerFallback ?? true)
                    let hasNextModelInChain = (index + 1 < prioritizedChain.count)

                    if isRateLimitError, rateLimitMode.isRateLimited {
                        let cooldownWait = rateLimitCoordinator.recordRateLimitHit(
                            for: model,
                            retryAttempt: cooldownRetryAttempt,
                            mode: rateLimitMode
                        )
                        // Если модель единственная (или последняя в цепочке) — ждём восстановления минутного окна (Retry-Cooldown) и повторяем запрос;
                        // если же в цепочке есть следующая модель, управление сразу переходит к штатному фолбэку ниже (AC-13.3 / DRY).
                        if !hasNextModelInChain,
                           cooldownRetryAttempt < LLMRateLimitTokens.maxCooldownRetriesPerStep,
                           !Task.isCancelled {
                            cooldownRetryAttempt += 1
                            let currentRetryAttempt = cooldownRetryAttempt
                            let waitSecs = max(1, Int(cooldownWait.components.seconds))
                            await Self.emitStepLog(level: .warning, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                                AppStrings.runtimeLLMRateLimitCooldownRetry(
                                    modelTitle: model.title,
                                    waitSeconds: waitSecs,
                                    attempt: currentRetryAttempt,
                                    maxAttempts: LLMRateLimitTokens.maxCooldownRetriesPerStep
                                )
                            }
                            try? await sleepProvider(cooldownWait)
                            rateLimitCoordinator.clearCooldownAfterRetryWait(for: model)
                            if !Task.isCancelled {
                                continue
                            }
                        }
                    }

                    if canFallback, hasNextModelInChain {
                        let nextModel = prioritizedChain[index + 1]
                        await Self.emitStepLog(level: .warning, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                            AppStrings.runtimeLLMFallbackTriggered(
                                failedModel: model.title,
                                nextModel: nextModel.title,
                                reason: reason
                            )
                        }
                        break
                    } else {
                        let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)
                        let fallbackUsage = Self.estimateFallbackUsage(
                            messages: effectiveMessages,
                            systemPromptTokens: systemPromptTokens,
                            tools: tools,
                            outputText: "",
                            toolCalls: []
                        )
                        let resolvedBustReason: AgentCacheBustReason = index > 0 ? .modelFallback : prefixPrep.cacheBustReason
                        await onStepTelemetryEmitted?(
                            Self.makeStepTelemetryReport(
                                actorTag: actorTag,
                                moduleKind: moduleKind,
                                model: model,
                                usage: fallbackUsage,
                                systemPromptTokens: systemPromptTokens,
                                declaredToolCount: tools.count,
                                toolCallsEmittedCount: 0,
                                ttftMilliseconds: durationMs,
                                durationMilliseconds: durationMs,
                                finishStatus: isCancelled ? .cancelled : .failed,
                                prefixPrep: prefixPrep,
                                cacheBustReason: resolvedBustReason,
                                prefixSignatureHash: cacheHints.prefixSignatureHash,
                                branchIsolatedSavedTokens: branchIsolatedSavedTokens,
                                progressiveDisclosureSavedTokens: resolvedProgressiveSaved,
                                consumedReadMetrics: consumedReadMetrics,
                                compactionResult: compactionResult
                            )
                        )
                        let failedMessage = await MainActor.run {
                            AppStrings.runtimeLLMRequestFailed(modelTitle: model.title, reason: reason)
                        }
                        await onLogEmitted(AgentRuntimeLogRecord(level: .error, actorTag: actorTag, message: failedMessage))
                        return .failure(errorMessage: failedMessage)
                    }
                }
            }
        }

        let noModelMsg = await MainActor.run { AppStrings.runtimeLLMNoModelConfigured }
        return .failure(errorMessage: noModelMsg)
    }

    /// Выполняет одиночный вызов кодинг-инструмента рабочей области с захватом файлового чекпоинта, расчётом `+N/-M` диффа, дедупликацией Контура #4 по `SHA-256` и публикацией шага в UI (`100% DRY`).
    public func executeWorkspaceToolCall(
        call: AgentToolCall,
        toolContext: AgentToolExecutionContext,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> (result: AgentToolResult, completedStep: ConversationAgentStepItem) {
        let summary = toolDispatcher.summarizeArguments(for: call)
        let resolvedToolKind = AgentToolKind(rawValue: call.toolName)
        let isFileMutation = resolvedToolKind?.isFileMutation == true
        let isFileTool = resolvedToolKind?.isFileOperation == true
        let targetPath = summary.isEmpty ? nil : summary
        let resolvedMutationURL: URL? = if isFileMutation, let targetPath {
            Self.resolveWorkspaceFileURL(for: targetPath, rootURL: toolContext.workspaceAuthority.rootDirectoryURL)
        } else {
            nil
        }

        if isFileMutation, let targetPath {
            await onCaptureFileCheckpoint?(targetPath)
        }

        var oldContent: String? = nil
        if let resolvedMutationURL {
            oldContent = try? String(contentsOf: resolvedMutationURL, encoding: .utf8)
        }

        let stepID = UUID()
        let processKind: ConversationProcessKind = if let toolKind = resolvedToolKind {
            .tool(toolKind)
        } else {
            .custom(call.toolName)
        }

        let runningStep = ConversationAgentStepItem(
            id: stepID,
            kind: processKind,
            title: call.toolName,
            targetLabel: targetPath,
            filePath: isFileTool ? targetPath : nil,
            status: .running
        )
        await onStepStarted?(runningStep)

        let toolClock = ContinuousClock()
        let toolStartTime = toolClock.now
        let outcome = await toolDispatcher.dispatch(call: call, context: toolContext)
        let toolDurationMs = Self.elapsedMilliseconds(from: toolStartTime, using: toolClock)

        await onWorkspaceToolCompleted?(call, outcome.result)

        var diffStat: AgentDiffLineStat? = nil
        if let resolvedMutationURL {
            let newContent = (try? String(contentsOf: resolvedMutationURL, encoding: .utf8)) ?? ""
            diffStat = ConversationContentParser.computeLineDiffStat(oldText: oldContent, newText: newContent)
        }

        let effectiveResult = applyContour4ReadCacheOrInvalidation(
            call: call,
            resolvedToolKind: resolvedToolKind,
            targetPath: targetPath,
            rawResult: outcome.result,
            toolContext: toolContext
        )

        let completedStep = ConversationAgentStepItem(
            id: stepID,
            kind: processKind,
            title: call.toolName,
            targetLabel: targetPath,
            filePath: isFileTool ? targetPath : nil,
            diffStat: diffStat,
            durationMilliseconds: toolDurationMs,
            status: effectiveResult.isError ? .failed : .succeeded,
            detailContent: outcome.result.content
        )
        await onStepCompleted?(completedStep)

        for log in outcome.emittedLogs {
            await onLogEmitted(log)
        }

        return (effectiveResult, completedStep)
    }

    // MARK: - Внутренняя координация Контуров #4 и #5 (SHA-256 Read Cache & Invalidation)

    private func applyContour4ReadCacheOrInvalidation(
        call: AgentToolCall,
        resolvedToolKind: AgentToolKind?,
        targetPath: String?,
        rawResult: AgentToolResult,
        toolContext: AgentToolExecutionContext
    ) -> AgentToolResult {
        guard !rawResult.isError else { return rawResult }
        let sessionID = toolContext.sessionID
        let actorTag = toolContext.actorTag
        let moduleKind = toolContext.activeModuleKind ?? .thinking
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)

        switch resolvedToolKind {
        case .readFile:
            let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
            let rawPath = (args[AgentToolTokens.pathParam] as? String) ?? targetPath ?? ""
            let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
                path: rawPath,
                startLine: args[AgentToolTokens.startLineParam] as? Int,
                endLine: args[AgentToolTokens.endLineParam] as? Int
            )
            return deduplicateReadToolResult(targetKey: targetKey, branchKey: branchKey, rawResult: rawResult)

        case .queryContext:
            let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
            let query = (args[AgentToolTokens.nodeIDParam] as? String)
                ?? (args[AgentToolTokens.queryParam] as? String)
                ?? targetPath
                ?? ""
            let targetKey = ToolOutputReadCacheStore.makeQueryContextTargetKey(
                query: query,
                depth: args[AgentToolTokens.depthParam] as? Int,
                includeAST: args[AgentToolTokens.includeASTParam] as? Bool
            )
            return deduplicateReadToolResult(targetKey: targetKey, branchKey: branchKey, rawResult: rawResult)

        case .writeFile, .editFile:
            var invalidatedPaths = Set(rawResult.modifiedRelativePaths)
            if let targetPath, !targetPath.isEmpty {
                invalidatedPaths.insert(targetPath)
            }
            for path in invalidatedPaths {
                readCacheStore.invalidateFile(sessionID: sessionID, relativePath: path)
            }
            return rawResult

        case .runCommand:
            readCacheStore.invalidateBranchOnCommandOrCompaction(
                sessionID: sessionID,
                actorTag: actorTag,
                moduleKind: moduleKind
            )
            return rawResult

        case .searchCodebase, .delegateSubagent,
             .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot,
             .none:
            return rawResult
        }
    }

    /// Единый хелпер дедупликации операций чтения (`read_file` и `query_context`) по `SHA-256` в Контуре #4 (`100% DRY`).
    private func deduplicateReadToolResult(
        targetKey: String,
        branchKey: AgentBranchCacheKey,
        rawResult: AgentToolResult
    ) -> AgentToolResult {
        let stepIndex = readCacheStore.currentStepIndex(for: branchKey)
        let dedup = readCacheStore.deduplicateIfUnchanged(
            sessionID: branchKey.sessionID,
            actorTag: branchKey.actorTag,
            moduleKind: branchKey.moduleKind,
            stepIndex: stepIndex,
            toolName: rawResult.toolName,
            targetKey: targetKey,
            freshOutput: rawResult.content
        )
        guard dedup.wasCacheHit else {
            return rawResult
        }
        readCacheStore.recordReadCacheHit(branchKey: branchKey, savedTokens: dedup.savedTokens)
        return AgentToolResult(
            toolCallID: rawResult.toolCallID,
            toolName: rawResult.toolName,
            content: dedup.output,
            isError: false,
            modifiedRelativePaths: rawResult.modifiedRelativePaths
        )
    }

    /// Единый построитель `CognitiveStepTelemetryReport` и `AgentStepCacheAnalytics` для успешного и ошибочного завершения шага (`100% DRY`).
    private static func makeStepTelemetryReport(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        model: LLMModelDescriptor,
        usage: LLMTokenUsage,
        systemPromptTokens: Int,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        prefixPrep: BranchPrefixPreparationResult,
        cacheBustReason: AgentCacheBustReason,
        prefixSignatureHash: String,
        branchIsolatedSavedTokens: Int,
        progressiveDisclosureSavedTokens: Int,
        consumedReadMetrics: (hitsCount: Int, savedTokens: Int),
        compactionResult: ContextCompactionResult
    ) -> CognitiveStepTelemetryReport {
        let stepCacheAnalytics = AgentStepCacheAnalytics(
            windowState: prefixPrep.windowState,
            cacheBustReason: cacheBustReason,
            prefixHash: prefixSignatureHash,
            isSystemPromptPinned: prefixPrep.isSystemPromptPinned,
            branchIsolatedSavedTokens: branchIsolatedSavedTokens,
            progressiveDisclosureSavedTokens: progressiveDisclosureSavedTokens,
            readCacheHitsCount: consumedReadMetrics.hitsCount,
            readCacheSavedTokens: consumedReadMetrics.savedTokens,
            compactionApplied: compactionResult.compactionApplied,
            compactedMessagesCount: compactionResult.compactedMessagesCount,
            compactionSavedTokens: compactionResult.savedTokens
        )
        return CognitiveStepTelemetryReport(
            actorTag: actorTag,
            moduleKind: moduleKind,
            providerKind: model.provider,
            modelID: model.modelIdentifier,
            modelDisplayName: model.title,
            usage: usage,
            systemPromptTokens: systemPromptTokens,
            declaredToolCount: declaredToolCount,
            toolCallsEmittedCount: toolCallsEmittedCount,
            ttftMilliseconds: ttftMilliseconds,
            durationMilliseconds: durationMilliseconds,
            finishStatus: finishStatus,
            cacheAnalytics: stepCacheAnalytics
        )
    }

    // MARK: - Helpers

    private static func emitStepLog(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        messageBuilder: @MainActor @Sendable () -> String
    ) async {
        let message = await MainActor.run(body: messageBuilder)
        await onLogEmitted(AgentRuntimeLogRecord(level: level, actorTag: actorTag, message: message))
    }

    public static func elapsedMilliseconds(from start: ContinuousClock.Instant, using clock: ContinuousClock) -> Int {
        max(
            SandboxTokens.minimumDurationMilliseconds,
            SandboxTokens.elapsedMilliseconds(from: start, to: clock.now)
        )
    }

    public static func isCancellationError(_ error: any Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    private static func resolveWorkspaceFileURL(for rawPath: String, rootURL: URL) -> URL {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            return URL(fileURLWithPath: trimmed).standardizedFileURL
        }
        return rootURL.appendingPathComponent(trimmed).standardizedFileURL
    }

    public static func needsParagraphSeparator(prior: String, addition: String) -> Bool {
        !prior.isEmpty && !addition.isEmpty && !prior.hasSuffix(newlineString) && !addition.hasPrefix(newlineString)
    }

    public static func combineStepTexts(prior: String, addition: String) -> String {
        guard !addition.isEmpty else { return prior }
        guard !prior.isEmpty else { return addition }
        if needsParagraphSeparator(prior: prior, addition: addition) {
            return prior + paragraphSeparator + addition
        }
        return prior + addition
    }

    private enum FallbackSummaryTokens {
        static let completedWithFilesPrefix = "Выполнение завершено. Обновлены файлы: "
        static let completedStepsPrefix = "Выполнение завершено (выполнено шагов: "
        static let completedStepsSuffix = ")."
        static let fileListSeparator = ", "
    }

    /// Формирует детерминированное итоговое уведомление о завершении хода, если модель завершила инструментальные шаги без финального текстового блока.
    public static func fallbackCompletionSummary(
        modifiedPaths: [String],
        executedSteps: [ConversationAgentStepItem]
    ) -> String {
        if !modifiedPaths.isEmpty {
            return "\(FallbackSummaryTokens.completedWithFilesPrefix)\(modifiedPaths.joined(separator: FallbackSummaryTokens.fileListSeparator))."
        }
        return "\(FallbackSummaryTokens.completedStepsPrefix)\(executedSteps.count)\(FallbackSummaryTokens.completedStepsSuffix)"
    }

    /// Детерминированный фолбэк-расчёт `LLMTokenUsage`, если кастомный локальный сервер или мок не прислал SSE-событие `.usage` (`AC-5`).
    public static func estimateFallbackUsage(
        messages: [LLMChatMessage],
        systemPromptTokens: Int,
        tools: [AgentToolDefinition],
        outputText: String,
        toolCalls: [AgentToolCall]
    ) -> LLMTokenUsage {
        let messageTokens = messages.reduce(0) { sum, msg in
            let textTokens = HarnessRuleParser.estimateTokens(for: msg.content)
            let callsTokens = msg.toolCalls.reduce(0) { callSum, call in
                callSum + HarnessRuleParser.estimateTokens(for: call.toolName + call.argumentsJSON)
            }
            return sum + textTokens + callsTokens
        }
        let toolsSchemaTokens = tools.reduce(0) { sum, tool in
            let propText = tool.properties.map { "\($0.name):\($0.type):\($0.description)" }.joined()
            return sum + HarnessRuleParser.estimateTokens(for: tool.name + tool.description + propText)
        }
        let estimatedInput = max(1, systemPromptTokens + messageTokens + toolsSchemaTokens)

        let outputTextTokens = outputText.isEmpty ? 0 : HarnessRuleParser.estimateTokens(for: outputText)
        let outputToolTokens = toolCalls.reduce(0) { sum, call in
            sum + HarnessRuleParser.estimateTokens(for: call.toolName + call.argumentsJSON)
        }
        let estimatedOutput = outputTextTokens + outputToolTokens

        return LLMTokenUsage(
            inputTokens: estimatedInput,
            outputTokens: estimatedOutput,
            cacheReadInputTokens: 0,
            cacheCreationInputTokens: 0,
            reasoningOutputTokens: 0
        )
    }
}

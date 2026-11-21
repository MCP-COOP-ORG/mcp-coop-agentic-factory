// ABOUTME: EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor.swift
// ROLE: Единый исполнитель потокового шага LLM (поверх LLMModelFailoverChainRunner) и атомарного шага инструмента рабочей области с кэшированием Контуров #1–#5.
// BOUNDARIES: Запрещено дублировать стейт-машину ротации/429-кулдауна LLMModelFailoverChainRunner и добавлять UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import CommonFoundation
import EngineSandbox
import SystemHarness

/// Результат выполнения одного потокового обращения к цепочке моделей когнитивного узла (`[THK]`, `[DEC]`, `[EXC]`).
package enum CognitiveSingleStepOutcome: Sendable, Equatable {
    case success(text: String, toolCalls: [AgentToolCall])
    case failure(errorMessage: String)
}

/// Типизированные текстовые константы `CognitiveNodeChainExecutor` (`Zero-Hardcode`).
package enum CognitiveChainTokens: Sendable {
    package static let newlineString = "\n"
    package static let paragraphSeparator = "\n\n"
    package static let completedWithFilesPrefix = "Execution completed. Updated files: "
    package static let completedWithFilesSuffix = "."
    package static let completedStepsPrefix = "Execution completed (steps executed: "
    package static let completedStepsSuffix = ")."
    package static let fileListSeparator = ", "
    package static let toolSchemaFieldSeparator = ":"
}

/// Единый `Sendable`-сервис выполнения потокового шага к цепочке моделей LLM с автоматическим failover
/// и атомарного исполнения файлового/терминального инструмента (`100% DRY` между `Loop` и `Graph`).
package struct CognitiveNodeChainExecutor: Sendable {
    package static let newlineString = CognitiveChainTokens.newlineString
    package static let paragraphSeparator = CognitiveChainTokens.paragraphSeparator

    private let keychainStore: any LLMKeychainStoring
    private let llmClient: any LLMStreamingClientProtocol
    private let toolDispatcher: any AgentToolDispatching
    package let promptCacheCoordinator: BranchPromptCacheCoordinator
    package let readCacheStore: ToolOutputReadCacheStore
    package let failoverRunner: LLMModelFailoverChainRunner

    package var rateLimitCoordinator: LLMRateLimitThrottleCoordinator {
        failoverRunner.rateLimitCoordinator
    }

    package var rateLimitMode: AgentAPIRateLimitMode {
        failoverRunner.rateLimitMode
    }

    package init(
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
        self.failoverRunner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode,
            sleepProvider: sleepProvider
        )
    }

    /// Выполняет одиночный потоковый запрос к цепочке моделей `chain`, делегируя ротацию, пейсинг, `429`-кулдаун и
    /// фолбэк в `LLMModelFailoverChainRunner`.
    package func executeStepWithFallback(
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
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onPartialStepReset: @escaping @Sendable () async -> Void,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveSingleStepOutcome {
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        let prefixPrep = promptCacheCoordinator.prepareStepPrefix(
            sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind,
            candidateSystemPrompt: systemPrompt, tools: tools, contextGraph: contextGraph
        )
        let effectiveSystemPrompt = prefixPrep.effectiveSystemPrompt
        let systemPromptTokens = effectiveSystemPrompt.map { HarnessRuleParser.estimateTokens(for: $0) } ?? 0

        let preMaskedMessages = promptCacheCoordinator.applyExistingCompactedPassports(
            to: messages,
            branchKey: branchKey
        )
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
        let estimatedStepInputTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: effectiveSystemPrompt, messages: effectiveMessages
        )

        let buildTelemetry: @Sendable (
            LLMModelDescriptor, LLMTokenUsage, Int, Int, Int, AgentTelemetryStepFinishStatus, AgentCacheBustReason, Bool
        )
            -> CognitiveStepTelemetryReport =
            { model, usage, callsCount, ttftMs, durationMs, finishStatus, bustReason, didFallback in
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
                    declaredToolCount: tools.count, toolCallsEmittedCount: callsCount,
                    ttftMilliseconds: ttftMs, durationMilliseconds: durationMs,
                    finishStatus: finishStatus, cacheAnalytics: analytics,
                    wasFailoverAttempt: didFallback
                )
            }

        let chainOutcome: LLMChainExecutionOutcome<(text: String, toolCalls: [AgentToolCall])> = await failoverRunner
            .execute(
                actorTag: actorTag,
                chain: chain,
                estimatedInputTokens: estimatedStepInputTokens,
                emitNoModelLog: false,
                onLogEmitted: onLogEmitted,
                onStepTelemetryEmitted: onStepTelemetryEmitted,
                onAttemptFailed: { failureCtx in
                    if emitChunksToChat, canResetEntireMessageOnFailure, !failureCtx.isCancelled {
                        await onPartialStepReset()
                    }
                },
                makeTerminalFailureTelemetry: { failureCtx in
                    let fallbackUsage = Self.estimateFallbackUsage(
                        messages: effectiveMessages, systemPromptTokens: systemPromptTokens,
                        tools: tools, outputText: "", toolCalls: []
                    )
                    let bustReason: AgentCacheBustReason = failureCtx.didFallback ? .modelFallback : prefixPrep
                        .cacheBustReason
                    return buildTelemetry(
                        failureCtx.model, fallbackUsage, 0,
                        failureCtx.durationMilliseconds, failureCtx.durationMilliseconds,
                        failureCtx.isCancelled ? .cancelled : .failed, bustReason, failureCtx.didFallback
                    )
                },
                attemptOperation: { attemptCtx in
                    guard let rawKey = try keychainStore.loadAPIKey(forModelID: attemptCtx.model.id),
                          let apiKey = rawKey.trimmedNonEmpty else {
                        throw LLMRuntimeError.missingAPIKey(modelTitle: attemptCtx.model.title)
                    }

                    let request = LLMChatRequest(
                        model: attemptCtx.model, apiKey: apiKey, messages: effectiveMessages,
                        systemPrompt: effectiveSystemPrompt, tools: tools, cacheHints: cacheHints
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
                            if firstTokenInstant == nil {
                                firstTokenInstant = stepClock.now
                            }
                            if emitChunksToChat {
                                if stepText.isEmpty, Self.needsParagraphSeparator(
                                    prior: priorAccumulatedResponse,
                                    addition: chunk
                                ) {
                                    await onChunkEmitted(Self.paragraphSeparator)
                                }
                                await onChunkEmitted(chunk)
                            }
                            stepText += chunk
                            if emitChunksToChat,
                               let onStreamingCheckpoint,
                               stepText.count - lastCheckpointedLength >= SandboxTokens
                                   .streamingPersistenceCheckpointCharacterInterval {
                                lastCheckpointedLength = stepText.count
                                let combined = Self.combineStepTexts(
                                    prior: priorAccumulatedResponse,
                                    addition: stepText
                                )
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
                        messages: effectiveMessages, systemPromptTokens: systemPromptTokens,
                        tools: tools, outputText: stepText, toolCalls: stepToolCalls
                    )
                    let finishStatus: AgentTelemetryStepFinishStatus = stepToolCalls.isEmpty ? .completed : .toolCalls
                    let resolvedBustReason: AgentCacheBustReason = if attemptCtx.didFallback {
                        .modelFallback
                    } else if compactionResult.compactionApplied, prefixPrep.cacheBustReason == .none {
                        .compactionApplied
                    } else {
                        prefixPrep.cacheBustReason
                    }

                    let report = buildTelemetry(
                        attemptCtx.model, resolvedUsage, stepToolCalls.count,
                        ttftMs, durationMs, finishStatus, resolvedBustReason, attemptCtx.didFallback
                    )
                    return LLMChainAttemptSuccess(
                        value: (text: stepText, toolCalls: stepToolCalls),
                        usage: resolvedUsage,
                        telemetryReport: report
                    )
                }
            )

        switch chainOutcome {
        case let .success(payload, _, _, _):
            return .success(text: payload.text, toolCalls: payload.toolCalls)
        case let .failure(errorMessage, _):
            return .failure(errorMessage: errorMessage)
        }
    }

    /// Выполняет вызов кодинг-инструмента рабочей области с захватом чекпоинта, расчётом `+N/-M` диффа и дедупликацией
    /// чтения Контура #4 по `SHA-256`.
    package func executeWorkspaceToolCall(
        call: AgentToolCall,
        toolContext: AgentToolExecutionContext,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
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

        let oldContent = resolvedMutationURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let stepID = UUID()
        let processKind: ConversationProcessKind = resolvedToolKind.map { .tool($0) } ?? .custom(call.toolName)

        let runningStep = ConversationAgentStepItem(
            id: stepID, kind: processKind, title: call.toolName,
            targetLabel: targetPath, filePath: isFileTool ? targetPath : nil, status: .running
        )
        await onStepStarted?(runningStep)

        let toolClock = ContinuousClock()
        let toolStartTime = toolClock.now
        let outcome = await toolDispatcher.dispatch(call: call, context: toolContext)
        let toolDurationMs = Self.elapsedMilliseconds(from: toolStartTime, using: toolClock)

        await onWorkspaceToolCompleted?(call, outcome.result)

        let diffStat: AgentDiffLineStat? = resolvedMutationURL.flatMap { url in
            let newContent = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            return ConversationContentParser.computeLineDiffStat(oldText: oldContent, newText: newContent)
        }

        let effectiveResult = applyContour4ReadCacheOrInvalidation(
            call: call, resolvedToolKind: resolvedToolKind,
            targetPath: targetPath, rawResult: outcome.result, toolContext: toolContext
        )

        let completedStep = ConversationAgentStepItem(
            id: stepID, kind: processKind, title: call.toolName,
            targetLabel: targetPath, filePath: isFileTool ? targetPath : nil,
            diffStat: diffStat, durationMilliseconds: toolDurationMs,
            status: effectiveResult.isError ? .failed : .succeeded,
            detailContent: outcome.result.content
        )
        await onStepCompleted?(completedStep)

        let activityLogger = AgentActivityLogger()
        let toolLogDetails: String? = effectiveResult.isError ? effectiveResult.content : targetPath
        let toolLogRecord = activityLogger.makeToolExecutionRecord(
            actorTag: toolContext.actorTag,
            toolName: call.toolName,
            target: targetPath,
            isError: effectiveResult.isError,
            details: toolLogDetails,
            durationMilliseconds: toolDurationMs
        )
        await onLogEmitted(toolLogRecord)

        for log in outcome.emittedLogs {
            await onLogEmitted(log)
        }
        return (effectiveResult, completedStep)
    }

    package static func elapsedMilliseconds(from start: ContinuousClock.Instant, using clock: ContinuousClock) -> Int {
        LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
    }

    package static func isCancellationError(_ error: any Error) -> Bool {
        LLMModelFailoverChainRunner.isCancellationError(error)
    }

    private static func resolveWorkspaceFileURL(for rawPath: String, rootURL: URL) -> URL {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            return URL(fileURLWithPath: trimmed).standardizedFileURL
        }
        return rootURL.appendingPathComponent(trimmed).standardizedFileURL
    }

    package static func needsParagraphSeparator(prior: String, addition: String) -> Bool {
        !prior.isEmpty && !addition.isEmpty && !prior.hasSuffix(newlineString) && !addition.hasPrefix(newlineString)
    }

    package static func combineStepTexts(prior: String, addition: String) -> String {
        guard !addition.isEmpty else { return prior }
        guard !prior.isEmpty else { return addition }
        return needsParagraphSeparator(prior: prior, addition: addition) ? (prior + paragraphSeparator + addition) :
            (prior + addition)
    }

    /// Формирует техническое резюме завершения хода, если модель выполнила инструментальные шаги без финального
    /// текстового блока.
    package static func fallbackCompletionSummary(
        modifiedPaths: [String],
        executedSteps: [ConversationAgentStepItem]
    ) -> String {
        if !modifiedPaths.isEmpty {
            return "\(CognitiveChainTokens.completedWithFilesPrefix)\(modifiedPaths.joined(separator: CognitiveChainTokens.fileListSeparator))\(CognitiveChainTokens.completedWithFilesSuffix)"
        }
        return "\(CognitiveChainTokens.completedStepsPrefix)\(executedSteps.count)\(CognitiveChainTokens.completedStepsSuffix)"
    }

    /// Детерминированный фолбэк-расчёт `LLMTokenUsage`, если провайдер не прислал событие `.usage`.
    package static func estimateFallbackUsage(
        messages: [LLMChatMessage],
        systemPromptTokens: Int,
        tools: [AgentToolDefinition],
        outputText: String,
        toolCalls: [AgentToolCall]
    ) -> LLMTokenUsage {
        let sep = CognitiveChainTokens.toolSchemaFieldSeparator
        let messageTokens = messages.reduce(0) { sum, msg in
            let callsTokens = msg.toolCalls
                .reduce(0) { $0 + HarnessRuleParser.estimateTokens(for: $1.toolName + $1.argumentsJSON) }
            return sum + HarnessRuleParser.estimateTokens(for: msg.content) + callsTokens
        }
        let toolsSchemaTokens = tools.reduce(0) { sum, tool in
            let propText = tool.properties.map { "\($0.name)\(sep)\($0.type)\(sep)\($0.description)" }.joined()
            return sum + HarnessRuleParser.estimateTokens(for: tool.name + tool.description + propText)
        }
        let estimatedInput = max(1, systemPromptTokens + messageTokens + toolsSchemaTokens)
        let outputTextTokens = outputText.isEmpty ? 0 : HarnessRuleParser.estimateTokens(for: outputText)
        let outputToolTokens = toolCalls
            .reduce(0) { $0 + HarnessRuleParser.estimateTokens(for: $1.toolName + $1.argumentsJSON) }
        return LLMTokenUsage(
            inputTokens: estimatedInput,
            outputTokens: outputTextTokens + outputToolTokens,
            cacheReadInputTokens: 0,
            cacheCreationInputTokens: 0,
            reasoningOutputTokens: 0
        )
    }
}

// ABOUTME: EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor.swift
// ROLE: Единый исполнитель потокового шага LLM (поверх LLMModelFailoverChainRunner) и атомарного шага инструмента рабочей области с кэшированием Контуров #1–#5.
// BOUNDARIES: Запрещено дублировать стейт-машину ротации/429-кулдауна LLMModelFailoverChainRunner и добавлять UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
package import Foundation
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

    let keychainStore: any LLMKeychainStoring
    let llmClient: any LLMStreamingClientProtocol
    private let toolDispatcher: any AgentToolDispatching
    package let promptCacheCoordinator: BranchPromptCacheCoordinator
    package let readCacheStore: ToolOutputReadCacheStore
    package let failoverRunner: LLMModelFailoverChainRunner

    // periphery:ignore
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
    // swiftlint:disable:next function_parameter_count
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
        let caching = prepareStepCachingContext(
            sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind,
            messages: messages, systemPrompt: systemPrompt, tools: tools,
            contextGraph: contextGraph, progressiveDisclosureSavedTokens: progressiveDisclosureSavedTokens
        )
        let telemetryContext = TelemetryBuilderContext(
            actorTag: actorTag, moduleKind: moduleKind, systemPromptTokens: caching.systemPromptTokens,
            declaredToolCount: tools.count, branchIsolatedSavedTokens: branchIsolatedSavedTokens,
            resolvedProgressiveSaved: caching.resolvedProgressiveSaved,
            consumedReadMetrics: caching.consumedReadMetrics,
            prefixPrep: caching.prefixPrep, compactionResult: caching.compactionResult,
            cacheHints: caching.cacheHints
        )

        let chainOutcome: LLMChainExecutionOutcome<(text: String, toolCalls: [AgentToolCall])> = await failoverRunner
            .execute(
                actorTag: actorTag,
                chain: chain,
                estimatedInputTokens: caching.estimatedInputTokens,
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
                        messages: caching.effectiveMessages, systemPromptTokens: caching.systemPromptTokens,
                        tools: tools, outputText: "", toolCalls: []
                    )
                    let bustReason: AgentCacheBustReason = failureCtx.didFallback
                        ? .modelFallback : caching.prefixPrep.cacheBustReason
                    return telemetryContext.build(
                        model: failureCtx.model, usage: fallbackUsage, callsCount: 0,
                        ttftMs: failureCtx.durationMilliseconds, durationMs: failureCtx.durationMilliseconds,
                        finishStatus: failureCtx.isCancelled ? .cancelled : .failed,
                        bustReason: bustReason, didFallback: failureCtx.didFallback
                    )
                },
                attemptOperation: { attemptCtx in
                    try await executeStreamAttempt(
                        attemptCtx: attemptCtx, caching: caching, telemetryContext: telemetryContext,
                        tools: tools, priorAccumulatedResponse: priorAccumulatedResponse,
                        emitChunksToChat: emitChunksToChat, onChunkEmitted: onChunkEmitted,
                        onStreamingCheckpoint: onStreamingCheckpoint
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

        await emitWorkspaceToolLogs(
            actorTag: toolContext.actorTag,
            toolName: call.toolName,
            targetPath: targetPath,
            effectiveResult: effectiveResult,
            durationMilliseconds: toolDurationMs,
            emittedLogs: outcome.emittedLogs,
            onLogEmitted: onLogEmitted
        )
        return (effectiveResult, completedStep)
    }

    // swiftlint:disable:next function_parameter_count
    private func emitWorkspaceToolLogs(
        actorTag: AgentActorTag,
        toolName: String,
        targetPath: String?,
        effectiveResult: AgentToolResult,
        durationMilliseconds: Int,
        emittedLogs: [AgentRuntimeLogRecord],
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
    ) async {
        let activityLogger = AgentActivityLogger()
        let toolLogDetails: String? = effectiveResult.isError ? effectiveResult.content : targetPath
        let toolLogRecord = activityLogger.makeToolExecutionRecord(
            actorTag: actorTag,
            toolName: toolName,
            target: targetPath,
            isError: effectiveResult.isError,
            details: toolLogDetails,
            durationMilliseconds: durationMilliseconds
        )
        await onLogEmitted(toolLogRecord)

        for log in emittedLogs {
            await onLogEmitted(log)
        }
    }

    package static func elapsedMilliseconds(from start: ContinuousClock.Instant, using clock: ContinuousClock) -> Int {
        LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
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

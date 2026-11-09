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
        finishStatus: AgentTelemetryStepFinishStatus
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

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher()
    ) {
        self.keychainStore = keychainStore
        self.llmClient = llmClient
        self.toolDispatcher = toolDispatcher
    }

    /// Выполняет одиночный потоковый запрос к цепочке моделей `chain` с автоматическим фолбэком при сетевых, квотных или ключевых ошибках (`SDD AC-7`).
    public func executeStepWithFallback(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind = .thinking,
        chain: [LLMModelDescriptor],
        messages: [LLMChatMessage],
        systemPrompt: String?,
        tools: [AgentToolDefinition],
        priorAccumulatedResponse: String = "",
        canResetEntireMessageOnFailure: Bool = false,
        emitChunksToChat: Bool = true,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStreamingCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveSingleStepOutcome {
        let systemPromptTokens = systemPrompt.map { HarnessRuleParser.estimateTokens(for: $0) } ?? 0

        for (index, model) in chain.enumerated() {
            let startMessage = await MainActor.run {
                AppStrings.runtimeLLMRequestStarted(
                    modelTitle: model.title,
                    provider: model.provider,
                    modelID: model.modelIdentifier
                )
            }
            await onLogEmitted(AgentRuntimeLogRecord(level: .info, actorTag: actorTag, message: startMessage))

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
                    messages: messages,
                    systemPrompt: systemPrompt,
                    tools: tools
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
                    messages: messages,
                    systemPromptTokens: systemPromptTokens,
                    tools: tools,
                    outputText: stepText,
                    toolCalls: stepToolCalls
                )
                let finishStatus: AgentTelemetryStepFinishStatus = stepToolCalls.isEmpty ? .completed : .toolCalls

                await onStepTelemetryEmitted?(
                    CognitiveStepTelemetryReport(
                        actorTag: actorTag,
                        moduleKind: moduleKind,
                        providerKind: model.provider,
                        modelID: model.modelIdentifier,
                        modelDisplayName: model.title,
                        usage: resolvedUsage,
                        systemPromptTokens: systemPromptTokens,
                        declaredToolCount: tools.count,
                        toolCallsEmittedCount: stepToolCalls.count,
                        ttftMilliseconds: ttftMs,
                        durationMilliseconds: durationMs,
                        finishStatus: finishStatus
                    )
                )

                let successMessage = await MainActor.run {
                    AppStrings.runtimeLLMRequestSucceeded(modelTitle: model.title)
                }
                let telemetrySummary = " [In: \(AgentTelemetryTokens.formatCompactTokens(resolvedUsage.inputTokens)), Cached: \(AgentTelemetryTokens.formatCachedTokens(cached: resolvedUsage.cacheReadInputTokens, totalInput: resolvedUsage.inputTokens)), Out: \(AgentTelemetryTokens.formatCompactTokens(resolvedUsage.outputTokens))]"
                await onLogEmitted(AgentRuntimeLogRecord(level: .success, actorTag: actorTag, message: successMessage + telemetrySummary))
                return .success(text: stepText, toolCalls: stepToolCalls)
            } catch {
                if emitChunksToChat && canResetEntireMessageOnFailure {
                    await onPartialStepReset()
                }
                let reason = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                let canFallback = (error as? LLMRuntimeError)?.shouldTriggerFallback ?? true

                if canFallback, index + 1 < chain.count {
                    let nextModel = chain[index + 1]
                    let fallbackMessage = await MainActor.run {
                        AppStrings.runtimeLLMFallbackTriggered(
                            failedModel: model.title,
                            nextModel: nextModel.title,
                            reason: reason
                        )
                    }
                    await onLogEmitted(AgentRuntimeLogRecord(level: .warning, actorTag: actorTag, message: fallbackMessage))
                    continue
                } else {
                    let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)
                    let fallbackUsage = Self.estimateFallbackUsage(
                        messages: messages,
                        systemPromptTokens: systemPromptTokens,
                        tools: tools,
                        outputText: "",
                        toolCalls: []
                    )
                    await onStepTelemetryEmitted?(
                        CognitiveStepTelemetryReport(
                            actorTag: actorTag,
                            moduleKind: moduleKind,
                            providerKind: model.provider,
                            modelID: model.modelIdentifier,
                            modelDisplayName: model.title,
                            usage: fallbackUsage,
                            systemPromptTokens: systemPromptTokens,
                            declaredToolCount: tools.count,
                            toolCallsEmittedCount: 0,
                            ttftMilliseconds: durationMs,
                            durationMilliseconds: durationMs,
                            finishStatus: Task.isCancelled ? .cancelled : .failed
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

        let noModelMsg = await MainActor.run { AppStrings.runtimeLLMNoModelConfigured }
        return .failure(errorMessage: noModelMsg)
    }

    /// Выполняет одиночный вызов кодинг-инструмента рабочей области с захватом файлового чекпоинта, расчётом `+N/-M` диффа и публикацией шага в UI (`100% DRY`).
    public func executeWorkspaceToolCall(
        call: AgentToolCall,
        toolContext: AgentToolExecutionContext,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
    ) async -> (result: AgentToolResult, completedStep: ConversationAgentStepItem) {
        let summary = toolDispatcher.summarizeArguments(for: call)
        let resolvedToolKind = AgentToolKind(rawValue: call.toolName)
        let isFileMutation = resolvedToolKind?.isFileMutation == true
        let isFileTool = resolvedToolKind?.isFileOperation == true
        let targetPath = summary.isEmpty ? nil : summary

        if isFileMutation, let targetPath {
            await onCaptureFileCheckpoint?(targetPath)
        }

        var oldContent: String? = nil
        if isFileMutation, let targetPath {
            let fileURL = toolContext.workspaceAuthority.rootDirectoryURL.appendingPathComponent(targetPath)
            oldContent = try? String(contentsOf: fileURL, encoding: .utf8)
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

        var diffStat: AgentDiffLineStat? = nil
        if isFileMutation, let targetPath {
            let fileURL = toolContext.workspaceAuthority.rootDirectoryURL.appendingPathComponent(targetPath)
            let newContent = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
            diffStat = ConversationContentParser.computeLineDiffStat(oldText: oldContent, newText: newContent)
        }

        let completedStep = ConversationAgentStepItem(
            id: stepID,
            kind: processKind,
            title: call.toolName,
            targetLabel: targetPath,
            filePath: isFileTool ? targetPath : nil,
            diffStat: diffStat,
            durationMilliseconds: toolDurationMs,
            status: outcome.result.isError ? .failed : .succeeded,
            detailContent: outcome.result.content
        )
        await onStepCompleted?(completedStep)

        for log in outcome.emittedLogs {
            await onLogEmitted(log)
        }

        return (outcome.result, completedStep)
    }

    // MARK: - Helpers

    public static func elapsedMilliseconds(from start: ContinuousClock.Instant, using clock: ContinuousClock) -> Int {
        max(
            SandboxTokens.minimumDurationMilliseconds,
            SandboxTokens.elapsedMilliseconds(from: start, to: clock.now)
        )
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

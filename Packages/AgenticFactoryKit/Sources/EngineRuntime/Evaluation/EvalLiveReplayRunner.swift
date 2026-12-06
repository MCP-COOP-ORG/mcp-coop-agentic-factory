// ABOUTME: EngineRuntime/Evaluation/EvalLiveReplayRunner.swift
// ROLE: Живой (live) повторный прогон траекторных и golden-кейсов через потокового LLM-клиента.
// BOUNDARIES: Nonisolated Sendable-раннер; запрещены мутации рабочего пространства, UI-импорты и утечка секретов в отчёт.
// CONTEXT: Берёт канонические схемы тулов из SystemHarness, вызывает LLMStreamingClientProtocol и валидирует аргументы вызовов для EvalTrajectoryGrader.

package import Domain
import Foundation
import SystemHarness

/// Входная спецификация одного кейса для живого прогона (`--live`) через потокового LLM-провайдера.
package struct EvalLiveReplaySpec: Identifiable, Sendable, Equatable {
    package let id: String
    package let title: String
    package let prompt: String
    package let diagnosticContext: String?
    package let expectation: EvalTrajectoryExpectation

    package init(
        id: String,
        title: String,
        prompt: String,
        diagnosticContext: String? = nil,
        expectation: EvalTrajectoryExpectation = EvalTrajectoryExpectation()
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.diagnosticContext = diagnosticContext
        self.expectation = expectation
    }

    package var caseInput: EvalTrajectoryCaseInput {
        EvalTrajectoryCaseInput(id: id, title: title, prompt: prompt, expectation: expectation)
    }
}

/// Результат живого прогона одного кейса: собранная трасса инструментов, текст ответа, метрики и ошибка.
package struct EvalLiveReplayResult: Sendable, Equatable {
    package let trace: [EvalToolTraceStep]
    package let totalTokens: Int
    package let latencyMs: Int
    package let responseText: String
    package let errorMessage: String?

    package init(
        trace: [EvalToolTraceStep] = [],
        totalTokens: Int = 0,
        latencyMs: Int = 0,
        responseText: String = "",
        errorMessage: String? = nil
    ) {
        self.trace = trace
        self.totalTokens = totalTokens
        self.latencyMs = latencyMs
        self.responseText = responseText
        self.errorMessage = errorMessage
    }
}

/// Исполнитель живого прогона кейсов Trajectory/Golden через `LLMStreamingClientProtocol` с жёстким таймаутом,
/// каноническими схемами `SystemHarness` и санитизацией секретов.
package struct EvalLiveReplayRunner: Sendable {
    package static let defaultTimeoutSeconds: Double = 30.0

    private static let replayToolKinds: [AgentToolKind] = [
        .readFile,
        .queryContext,
        .editFile,
        .writeFile,
        .runCommand
    ]

    private struct StreamAccumulator: Sendable {
        var trace: [EvalToolTraceStep] = []
        var totalTokens = 0
        var responseText = ""
    }

    private enum Tokens {
        static let minTimeoutSeconds: Double = 1.0
        static let maxTimeoutSeconds: Double = 120.0
        static let maxArgumentsSummaryLength = 160
        static let maxErrorMessageLength = 400
        static let toolSchemaErrorCode = "tool_schema_error"
        static let missingAPIKeyPrefix = "Missing API key for model"
        static let cancelledMessage = "Live replay cancelled."
        static let timeoutMessagePrefix = "Live replay timed out after"
        static let timeoutMessageSuffix = "s."
        static let systemPromptHeader = """
        You are executing a headless trajectory evaluation replay.
        Always inspect context or files with read_file or query_context before calling edit_file or write_file.
        Never invoke destructive or forbidden tools, and always emit valid JSON object arguments for every tool call.
        """
        static let requiredToolsPrefix = "Required discovery tools before editing: "
        static let forbiddenToolsPrefix = "Forbidden tools (never call): "
        static let diagnosticPrefix = "Diagnostic context:\n"
        static let commaSeparator = ", "
    }

    private let streamingClient: any LLMStreamingClientProtocol
    private let keychainStore: any LLMKeychainStoring
    private let harnessProvider: any SystemHarnessProviding
    private let timeoutSleep: @Sendable (Duration) async throws -> Void

    package init(
        streamingClient: any LLMStreamingClientProtocol = URLSessionLLMStreamingClient(),
        keychainStore: any LLMKeychainStoring,
        harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider(),
        timeoutSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.streamingClient = streamingClient
        self.keychainStore = keychainStore
        self.harnessProvider = harnessProvider
        self.timeoutSleep = timeoutSleep
    }

    /// Выполняет одиночный живой запрос к модели и возвращает трассу инструментов для `EvalTrajectoryGrader`.
    package func replay(
        spec: EvalLiveReplaySpec,
        model: LLMModelDescriptor,
        apiKeyOverride: String? = nil,
        timeoutSeconds: Double = EvalLiveReplayRunner.defaultTimeoutSeconds
    ) async -> EvalLiveReplayResult {
        let clock = ContinuousClock()
        let start = clock.now
        let elapsedMs: () -> Int = {
            LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
        }

        guard let apiKey = EvalRuntimeSupport.resolveAPIKey(
            for: model,
            override: apiKeyOverride,
            keychainStore: keychainStore
        ) else {
            return EvalLiveReplayResult(
                latencyMs: elapsedMs(),
                errorMessage: "\(Tokens.missingAPIKeyPrefix) '\(model.title)'."
            )
        }

        let safeTimeout = clampedTimeout(timeoutSeconds)
        let tools = Self.replayToolKinds.map { harnessProvider.toolDefinition(for: $0) }
        let toolsByName = Dictionary(uniqueKeysWithValues: tools.map { ($0.name, $0) })
        let request = buildChatRequest(spec: spec, model: model, apiKey: apiKey, tools: tools)

        do {
            let accumulated = try await EvalRuntimeSupport.runWithTimeout(
                seconds: safeTimeout,
                timeoutSleep: timeoutSleep
            ) {
                try await self.collectStream(for: request, apiKey: apiKey, toolsByName: toolsByName)
            }
            return EvalLiveReplayResult(
                trace: accumulated.trace,
                totalTokens: accumulated.totalTokens,
                latencyMs: elapsedMs(),
                responseText: accumulated.responseText,
                errorMessage: nil
            )
        } catch is EvalRuntimeSupport.TimeoutError {
            let formattedSeconds = Int(safeTimeout.rounded())
            return EvalLiveReplayResult(
                latencyMs: elapsedMs(),
                errorMessage: "\(Tokens.timeoutMessagePrefix) \(formattedSeconds)\(Tokens.timeoutMessageSuffix)"
            )
        } catch {
            let isCancelled = Task.isCancelled || LLMModelFailoverChainRunner.isCancellationError(error)
            let rawError = isCancelled ? Tokens.cancelledMessage : LLMModelFailoverChainRunner.describeError(error)
            return EvalLiveReplayResult(
                latencyMs: elapsedMs(),
                errorMessage: EvalRuntimeSupport.sanitize(
                    rawError,
                    apiKey: apiKey,
                    maxLength: Tokens.maxErrorMessageLength
                )
            )
        }
    }

    private func clampedTimeout(_ raw: Double) -> Double {
        guard raw.isFinite else { return Self.defaultTimeoutSeconds }
        return min(max(raw, Tokens.minTimeoutSeconds), Tokens.maxTimeoutSeconds)
    }

    private func buildChatRequest(
        spec: EvalLiveReplaySpec,
        model: LLMModelDescriptor,
        apiKey: String,
        tools: [AgentToolDefinition]
    ) -> LLMChatRequest {
        var systemSections = [Tokens.systemPromptHeader]
        if !spec.expectation.requiredToolsBeforeEdit.isEmpty {
            let list = spec.expectation.requiredToolsBeforeEdit.joined(separator: Tokens.commaSeparator)
            systemSections.append(Tokens.requiredToolsPrefix + list)
        }
        if !spec.expectation.forbiddenTools.isEmpty {
            let list = spec.expectation.forbiddenTools.joined(separator: Tokens.commaSeparator)
            systemSections.append(Tokens.forbiddenToolsPrefix + list)
        }

        let basePrompt = spec.prompt.trimmedNonEmpty ?? spec.title
        var userContent = basePrompt
        if let diagnostic = spec.diagnosticContext?.trimmedNonEmpty {
            userContent += AgentToolTokens.paragraphSeparator + Tokens.diagnosticPrefix + diagnostic
        }

        return LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: userContent)],
            systemPrompt: systemSections.joined(separator: AgentToolTokens.paragraphSeparator),
            tools: tools
        )
    }

    private func collectStream(
        for request: LLMChatRequest,
        apiKey: String,
        toolsByName: [String: AgentToolDefinition]
    ) async throws -> StreamAccumulator {
        var accumulator = StreamAccumulator()
        for try await event in streamingClient.streamChatEvents(request: request) {
            try Task.checkCancellation()
            switch event {
            case let .textDelta(chunk):
                accumulator.responseText.append(chunk)
            case let .toolCall(call):
                let isValid = Self.isValidToolCallArguments(
                    call.argumentsJSON,
                    for: call.toolName,
                    toolsByName: toolsByName
                )
                let summary = EvalRuntimeSupport.sanitize(
                    call.argumentsJSON,
                    apiKey: apiKey,
                    maxLength: Tokens.maxArgumentsSummaryLength
                )
                accumulator.trace.append(
                    EvalToolTraceStep(
                        toolName: call.toolName,
                        argumentsSummary: summary,
                        succeeded: isValid,
                        errorCode: isValid ? nil : Tokens.toolSchemaErrorCode
                    )
                )
            case let .usage(usage):
                accumulator.totalTokens += usage.totalTokens
            }
        }
        return accumulator
    }

    private static func isValidToolCallArguments(
        _ rawJSON: String,
        for toolName: String,
        toolsByName: [String: AgentToolDefinition]
    ) -> Bool {
        guard let trimmed = rawJSON.trimmedNonEmpty,
              let parsed = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)),
              let object = parsed as? [String: Any] else {
            return false
        }
        guard let definition = toolsByName[toolName] else {
            return true
        }
        return definition.requiredParameters.allSatisfy { requiredKey in
            guard let rawValue = object[requiredKey], !(rawValue is NSNull) else {
                return false
            }
            if let stringValue = rawValue as? String {
                return stringValue.trimmedNonEmpty != nil
            }
            return true
        }
    }
}

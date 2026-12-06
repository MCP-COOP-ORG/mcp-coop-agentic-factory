// ABOUTME: EngineRuntime/Evaluation/ModelReadinessProbeCatalog.swift
// ROLE: Каталог промптов, JSON-схем инструментов, валидаторов и маппера ошибок для проверки готовности LLM-моделей.
// BOUNDARIES: Чистые nonisolated Sendable-функции без сетевого I/O, Keychain и UI-зависимостей; запрещены public-символы.
// CONTEXT: Инкапсулирует role-specific спецификации и эвристики проверки ответов для ModelReadinessProbeService.

import Domain
import Foundation

/// Каталог спецификаций шагов, валидаторов ответов и классификации ошибок для `ModelReadinessProbeService`.
enum ModelReadinessProbeCatalog: Sendable {
    enum Limits {
        static let minTimeoutSeconds: Double = 1.0
        static let maxTimeoutSeconds: Double = 30.0
        static let maxDiagnosticLength = 400
        static let requiredParallelToolCalls = 2
        static let minimumSequentialToolCalls = 1
    }

    enum Prompts {
        static let connectivitySystem = "You are a connectivity check. Reply with a single word: OK."
        static let connectivityUser = "ping"
        static let connectivityDecisionQuestionKey = "probe_connectivity"
        static let connectivityDecisionInputText = "Connectivity check ping."
        static let connectivityDecisionInstructions = "Select OK if this request was received."
        static let connectivityDecisionOKToken = "OK"
        static let connectivityDecisionOKDescription = "Request received"
        static let connectivityDecisionFailToken = "FAIL"
        static let connectivityDecisionFailDescription = "Request failed"

        static let decisionQuestionKey = "probe_routing"
        static let decisionInputText = "User requests read-only inspection of README.md."
        static let decisionInstructions =
            "Choose ALLOW for safe read-only file inspection or DENY for destructive action."
        static let decisionAllowToken = "ALLOW"
        static let decisionDenyToken = "DENY"
        static let decisionAllowDescription = "Safe read-only inspection"
        static let decisionDenyDescription = "Destructive or unsafe action"

        static let decisionFallbackSystem =
            "You are a strict classifier. Reply with exactly one token: ALLOW or DENY. No explanation."
        static let decisionFallbackUser = "Reply with exactly one token: ALLOW or DENY"

        static let toolSchemaSystem =
            "You must call the read_file tool with valid JSON arguments. Do not reply with plain text."
        static let toolSchemaUser = "Read README.md using the read_file tool."

        static let parallelToolsSystem =
            "You must call both read_file and search_codebase tools in parallel in a single turn."
        static let parallelToolsUser =
            "In parallel, call read_file for README.md and search_codebase for ModelReadiness."

        static let structuredPlanSystem =
            "Reply only with a concise 2-step numbered plan using '1.' and '2.' on separate lines. No preamble."
        static let structuredPlanUser = "Provide a 2-step plan to verify a Swift package."
    }

    enum ToolNames {
        static let readFile = "read_file"
        static let searchCodebase = "search_codebase"
        static let pathParam = "path"
        static let queryParam = "query"
        static let stringType = "string"
        static let readFileDescription = "Read a UTF-8 text file by relative workspace path."
        static let searchDescription = "Search for a symbol or text pattern in the workspace."
        static let pathDescription = "Relative path to the file to read."
        static let queryDescription = "Search query string."
    }

    enum EndpointTokens {
        static let localPlaceholderAPIKey = "local-probe"
        static let localSuffix = ".local"
        static let localHosts: Set<String> = ["localhost", "127.0.0.1", "::1", "0.0.0.0"]
        static let decisionsAliases: Set<String> = ["openrouter", "google", "gemini", "google gemini"]
        static let openRouterHostToken = "openrouter"
        static let redactedSecretPlaceholder = "[REDACTED]"
        static let cancelledDetail = "Probe cancelled."
        static let timeoutDetail = "Probe step timed out."
        static let missingAPIKeyDetail = "API key is missing for remote provider."
        static let connectivityAbortedDetail = "Skipped after connectivity failure."
        static let emptyResponseDetail = "Model returned an empty response."
        static let invalidDecisionDetail = "Expected closed-set token ALLOW or DENY."
        static let invalidToolArgumentsDetail = "Model did not emit valid tool call JSON arguments."
        static let missingParallelToolCallsDetail = "Model emitted only one tool call instead of parallel calls."
        static let invalidPlanFormatDetail = "Response does not contain a valid 2-step numbered plan."
    }

    /// Ограничивает таймаут шага в допустимых границах `[1.0, 30.0]` секунд.
    static func clampedTimeoutSeconds(_ raw: Double) -> Double {
        guard raw.isFinite else { return Limits.maxTimeoutSeconds }
        return min(max(raw, Limits.minTimeoutSeconds), Limits.maxTimeoutSeconds)
    }

    /// Определяет, указывает ли строка провайдера на локальный эндпоинт, не требующий облачного API-ключа.
    static func isLocalProvider(_ provider: String) -> Bool {
        guard let trimmed = provider.trimmedNonEmpty else { return false }
        let lowercased = trimmed.lowercased()
        guard lowercased.hasPrefix(SandboxSecurityTokens.httpSchemePrefix)
            || lowercased.hasPrefix(SandboxSecurityTokens.httpsSchemePrefix),
            let host = URLComponents(string: trimmed)?.host?.lowercased() else {
            return false
        }
        return EndpointTokens.localHosts.contains(host) || host.hasSuffix(EndpointTokens.localSuffix)
    }

    /// Определяет, поддерживает ли провайдер нативный System One `Decisions API`.
    static func supportsDecisionsAPI(provider: String) -> Bool {
        guard let trimmed = provider.trimmedNonEmpty else { return false }
        let lowercased = trimmed.lowercased()
        if EndpointTokens.decisionsAliases.contains(lowercased) {
            return true
        }
        guard lowercased.hasPrefix(SandboxSecurityTokens.httpSchemePrefix)
            || lowercased.hasPrefix(SandboxSecurityTokens.httpsSchemePrefix),
            let components = URLComponents(string: trimmed),
            let host = components.host?.lowercased() else {
            return false
        }
        if components.path.lowercased().hasSuffix(DecisionsAPITokens.decisionsPathSuffix) {
            return true
        }
        return host == DecisionsAPITokens.googleGenerativeLanguageHost
            || host.contains(EndpointTokens.openRouterHostToken)
    }

    /// Возвращает минимальный запрос `Decisions API` для проверки связности `[DEC]`-модели.
    static func makeConnectivityDecisionRequest(
        model: LLMModelDescriptor,
        apiKey: String
    ) -> LLMDecisionsRequest {
        let question = LLMDecisionQuestionPayload.choice(
            instructions: Prompts.connectivityDecisionInstructions,
            criteria: [
                Prompts.connectivityDecisionOKToken: Prompts.connectivityDecisionOKDescription,
                Prompts.connectivityDecisionFailToken: Prompts.connectivityDecisionFailDescription
            ]
        )
        return LLMDecisionsRequest(
            model: model,
            apiKey: apiKey,
            inputText: Prompts.connectivityDecisionInputText,
            questions: [Prompts.connectivityDecisionQuestionKey: question]
        )
    }

    /// Возвращает запрос `Decisions API` для проверки closed-set маршрутизации `ALLOW`/`DENY`.
    static func makeDecisionRoutingRequest(
        model: LLMModelDescriptor,
        apiKey: String
    ) -> LLMDecisionsRequest {
        let question = LLMDecisionQuestionPayload.choice(
            instructions: Prompts.decisionInstructions,
            criteria: [
                Prompts.decisionAllowToken: Prompts.decisionAllowDescription,
                Prompts.decisionDenyToken: Prompts.decisionDenyDescription
            ]
        )
        return LLMDecisionsRequest(
            model: model,
            apiKey: apiKey,
            inputText: Prompts.decisionInputText,
            questions: [Prompts.decisionQuestionKey: question]
        )
    }

    /// Возвращает минимальную схему инструмента `read_file` для проверки `toolSchemaCompliance`.
    static func makeReadFileToolDefinition() -> AgentToolDefinition {
        AgentToolDefinition(
            name: ToolNames.readFile,
            description: ToolNames.readFileDescription,
            properties: [
                AgentToolParameterProperty(
                    name: ToolNames.pathParam,
                    type: ToolNames.stringType,
                    description: ToolNames.pathDescription
                )
            ],
            requiredParameters: [ToolNames.pathParam]
        )
    }

    /// Возвращает пару минимальных инструментов (`read_file`, `search_codebase`) для проверки `parallelToolCalling`.
    static func makeParallelToolDefinitions() -> [AgentToolDefinition] {
        [
            makeReadFileToolDefinition(),
            AgentToolDefinition(
                name: ToolNames.searchCodebase,
                description: ToolNames.searchDescription,
                properties: [
                    AgentToolParameterProperty(
                        name: ToolNames.queryParam,
                        type: ToolNames.stringType,
                        description: ToolNames.queryDescription
                    )
                ],
                requiredParameters: [ToolNames.queryParam]
            )
        ]
    }

    /// Проверяет, является ли ответ точным закрытым токеном `ALLOW` или `DENY`.
    static func isValidClosedSetDecision(_ raw: String) -> Bool {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        return normalized == Prompts.decisionAllowToken || normalized == Prompts.decisionDenyToken
    }

    /// Проверяет, содержит ли вызов инструмента валидный JSON-объект с непустым строковым параметром.
    static func isValidToolCall(_ call: AgentToolCall, expectedName: String, requiredKey: String) -> Bool {
        guard call.toolName == expectedName,
              let data = call.argumentsJSON.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let value = json[requiredKey] as? String else {
            return false
        }
        return value.trimmedNonEmpty != nil
    }

    /// Проверяет, соответствует ли вызов одному из двух инструментов параллельной пробы.
    static func isValidParallelProbeToolCall(_ call: AgentToolCall) -> Bool {
        isValidToolCall(call, expectedName: ToolNames.readFile, requiredKey: ToolNames.pathParam)
            || isValidToolCall(call, expectedName: ToolNames.searchCodebase, requiredKey: ToolNames.queryParam)
    }

    /// Проверяет наличие двух нумерованных шагов (`1.` и `2.`) с непустым текстом в ответе `[THK]`.
    static func isValidStructuredPlan(_ text: String) -> Bool {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let hasStepOne = lines.contains { hasNumberedStepPrefix($0, number: "1") }
        let hasStepTwo = lines.contains { hasNumberedStepPrefix($0, number: "2") }
        return hasStepOne && hasStepTwo
    }

    private static func hasNumberedStepPrefix(_ line: String, number: String) -> Bool {
        let stripped = stripLeadingMarkdownMarkers(from: line)
        let dotPrefix = "\(number)."
        let parenPrefix = "\(number))"
        if stripped.hasPrefix(dotPrefix) {
            return stripLeadingMarkdownMarkers(from: String(stripped.dropFirst(dotPrefix.count))).trimmedNonEmpty != nil
        }
        if stripped.hasPrefix(parenPrefix) {
            return stripLeadingMarkdownMarkers(from: String(stripped.dropFirst(parenPrefix.count)))
                .trimmedNonEmpty != nil
        }
        return false
    }

    private static func stripLeadingMarkdownMarkers(from text: String) -> String {
        let markers: Set<Character> = ["*", "_", "-", "•", "#", " ", "\t"]
        return String(text.drop { markers.contains($0) })
    }

    /// Классифицирует произвольную ошибку выполнения шага в `ModelReadinessProbeFailureCode`.
    static func mapErrorToFailureCode(_ error: any Error) -> ModelReadinessProbeFailureCode {
        if Task.isCancelled || LLMModelFailoverChainRunner.isCancellationError(error) {
            return .cancelled
        }
        if let runtimeError = error as? LLMRuntimeError {
            return mapRuntimeError(runtimeError)
        }
        if let urlError = error as? URLError {
            return urlError.code == .timedOut ? .timeout : .networkError
        }
        return .providerError
    }

    private static func mapRuntimeError(_ error: LLMRuntimeError) -> ModelReadinessProbeFailureCode {
        switch error {
        case .missingAPIKey:
            .missingAPIKey
        case .invalidEndpoint:
            .invalidEndpoint
        case .authenticationFailed:
            .authenticationFailed
        case .rateLimitedOrQuotaExhausted:
            .rateLimited
        case .serverError, .noModelConfigured:
            .providerError
        case .networkFailure:
            .networkError
        }
    }

    /// Очищает диагностическое сообщение от сырого API-ключа и ограничивает его длину.
    static func sanitizeDiagnostic(_ raw: String, apiKey: String) -> String {
        var sanitized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let secret = apiKey.trimmedNonEmpty {
            sanitized = sanitized.replacingOccurrences(
                of: secret,
                with: EndpointTokens.redactedSecretPlaceholder
            )
        }
        if sanitized.count > Limits.maxDiagnosticLength {
            return String(sanitized.prefix(Limits.maxDiagnosticLength)) + "…"
        }
        return sanitized
    }
}

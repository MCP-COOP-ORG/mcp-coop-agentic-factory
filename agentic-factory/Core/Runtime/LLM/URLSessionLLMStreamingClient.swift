//
//  URLSessionLLMStreamingClient.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Сетевой потоковый клиент на базе URLSession.bytes с поддержкой протоколов SSE OpenAI-compatible и Anthropic Messages (AC-5, AC-6 / Sendable / Structured Concurrency)
//  Навигация для ИИ (Related Files):
//  - Доменные модели запроса и ошибки: Domain/Models/Runtime/LLMModelDomainModels.swift
//  - Контракт потокового клиента: Domain/Contracts/RuntimeContracts.swift
//  - Резолвер эндпоинтов провайдеров: Domain/Models/Runtime/LLMModelDomainModels.swift (LLMProviderEndpointResolver)
//

import Foundation

/// Клиент потокового вывода ответов LLM через URLSession SSE с поддержкой протоколов
/// OpenAI-compatible (`POST /v1/chat/completions`) и Anthropic (`POST /v1/messages`) (`AC-5`).
nonisolated public struct URLSessionLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    // MARK: - Системные константы протокола (Zero Magic Numbers & Strings)

    private static let httpPostMethod = "POST"
    private static let contentTypeHeader = "Content-Type"
    private static let acceptHeader = "Accept"
    private static let authorizationHeader = "Authorization"
    private static let anthropicAPIKeyHeader = "x-api-key"
    private static let anthropicVersionHeader = "anthropic-version"
    private static let refererHeader = "HTTP-Referer"
    private static let titleHeader = "X-Title"

    private static let applicationJsonValue = "application/json"
    private static let textEventStreamValue = "text/event-stream"
    private static let bearerPrefix = "Bearer "
    private static let anthropicVersionValue = "2023-06-01"
    private static let openRouterRefererValue = "https://mcp-coop.org"
    private static let openRouterTitleValue = "MCP Coop Agentic Factory"
    private static let openRouterProviderKeyword = "openrouter"

    private static let anthropicMaxTokens = 8192
    private static let sseDataPrefix = "data:"
    private static let sseEventPrefix = "event:"
    private static let commentPrefix = ":"
    private static let sseDoneMarker = "[DONE]"
    private static let maxErrorLines = 20
    private static let maxErrorCharacters = 4096

    private static let userRole = "user"
    private static let assistantRole = "assistant"
    private static let systemRole = "system"
    private static let defaultStreamErrorModelTitle = "LLM"
    private static let nonHTTPResponseErrorMessage = "Invalid non-HTTP response from server."
    private static let unknownOpenAISSEErrorMessage = "Unknown LLM SSE stream error"
    private static let unknownAnthropicSSEErrorMessage = "Unknown Anthropic SSE stream error"

    private enum JSONKeys {
        static let error = "error"
        static let message = "message"
        static let detail = "detail"
        static let code = "code"
        static let type = "type"
        static let choices = "choices"
        static let delta = "delta"
        static let content = "content"
        static let text = "text"
    }

    private enum HTTPStatus {
        static let successRange = 200...299
        static let unauthorized = 401
        static let paymentRequired = 402
        static let forbidden = 403
        static let tooManyRequests = 429
        static let defaultServerError = 500
        static let serverErrorRange = 500...599
    }

    // MARK: - Зависимости

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - LLMStreamingClientProtocol

    /// Запускает потоковый диалог с выбранной моделью LLM и возвращает асинхронный поток дельта-фрагментов текста.
    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let cleanKey = request.apiKey.trimmedNonEmpty else {
                        throw LLMRuntimeError.missingAPIKey(modelTitle: request.model.title)
                    }

                    let resolved = try LLMProviderEndpointResolver.resolve(provider: request.model.provider)
                    let urlRequest = try buildURLRequest(
                        request: request,
                        apiKey: cleanKey,
                        resolved: resolved
                    )

                    let (bytes, response) = try await session.bytes(for: urlRequest)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw LLMRuntimeError.networkFailure(message: Self.nonHTTPResponseErrorMessage)
                    }

                    guard HTTPStatus.successRange.contains(httpResponse.statusCode) else {
                        let error = try await parseHTTPError(
                            httpResponse: httpResponse,
                            bytes: bytes,
                            modelTitle: request.model.title
                        )
                        throw error
                    }

                    for try await line in bytes.lines {
                        try Task.checkCancellation()

                        if let chunk = try Self.parseSSEDataLine(line, wireProtocol: resolved.wireProtocol) {
                            continuation.yield(chunk)
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    // MARK: - Статический парсер SSE-строк (Unit-Testable Helper)

    /// Разбирает одну входящую строку протокола SSE (`data: ...`), извлекая текстовый дельта-фрагмент.
    /// Игнорирует комментарии (`:`), пустые строки, маркеры завершения (`[DONE]`) и служебные события framing (`AC-5`).
    nonisolated public static func parseSSEDataLine(
        _ line: String,
        wireProtocol: LLMWireProtocolKind
    ) throws(LLMRuntimeError) -> String? {
        guard let trimmed = line.trimmedNonEmpty, !trimmed.hasPrefix(commentPrefix) else {
            return nil
        }

        // Извлекаем полезную нагрузку за префиксом "data:"
        let payload: String
        if trimmed.hasPrefix(sseDataPrefix) {
            let rawPayload = trimmed.dropFirst(sseDataPrefix.count)
            payload = rawPayload.hasPrefix(" ") ? String(rawPayload.dropFirst()) : String(rawPayload)
        } else if trimmed.hasPrefix(sseEventPrefix) {
            // Служебные строки framing-событий (например, "event: content_block_delta") не несут текста
            return nil
        } else {
            payload = trimmed
        }

        if payload == sseDoneMarker || payload.isEmpty {
            return nil
        }

        guard let data = payload.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        // Проверяем наличие ошибки в теле SSE-сообщения
        if let errorDict = json[JSONKeys.error] as? [String: Any] {
            let message = (errorDict[JSONKeys.message] as? String) ?? unknownOpenAISSEErrorMessage
            let code = (errorDict[JSONKeys.code] as? Int) ?? HTTPStatus.defaultServerError
            throw mapStatusCodeToError(code, modelTitle: defaultStreamErrorModelTitle, message: message)
        }

        if let type = json[JSONKeys.type] as? String, type == JSONKeys.error {
            let message = (json[JSONKeys.message] as? String) ?? unknownAnthropicSSEErrorMessage
            throw .serverError(statusCode: HTTPStatus.defaultServerError, message: message)
        }

        switch wireProtocol {
        case .openAICompatible:
            if let choices = json[JSONKeys.choices] as? [[String: Any]], let firstChoice = choices.first {
                if let delta = firstChoice[JSONKeys.delta] as? [String: Any],
                   let content = delta[JSONKeys.content] as? String,
                   !content.isEmpty {
                    return content
                }
                if let message = firstChoice[JSONKeys.message] as? [String: Any],
                   let content = message[JSONKeys.content] as? String,
                   !content.isEmpty {
                    return content
                }
            }
            return nil

        case .anthropicMessages:
            if let delta = json[JSONKeys.delta] as? [String: Any],
               let text = delta[JSONKeys.text] as? String,
               !text.isEmpty {
                return text
            }
            return nil
        }
    }

    // MARK: - Формирование сетевого URLRequest

    private func buildURLRequest(
        request: LLMChatRequest,
        apiKey: String,
        resolved: (endpointURL: URL, wireProtocol: LLMWireProtocolKind)
    ) throws -> URLRequest {
        var urlRequest = URLRequest(url: resolved.endpointURL)
        urlRequest.httpMethod = Self.httpPostMethod
        urlRequest.setValue(Self.applicationJsonValue, forHTTPHeaderField: Self.contentTypeHeader)
        urlRequest.setValue(Self.textEventStreamValue, forHTTPHeaderField: Self.acceptHeader)

        switch resolved.wireProtocol {
        case .openAICompatible:
            urlRequest.setValue("\(Self.bearerPrefix)\(apiKey)", forHTTPHeaderField: Self.authorizationHeader)
            if request.model.provider.localizedCaseInsensitiveContains(Self.openRouterProviderKeyword) {
                urlRequest.setValue(Self.openRouterRefererValue, forHTTPHeaderField: Self.refererHeader)
                urlRequest.setValue(Self.openRouterTitleValue, forHTTPHeaderField: Self.titleHeader)
            }

            var messagesPayload: [OpenAIChatPayload.Message] = []
            if let systemPrompt = request.systemPrompt?.trimmedNonEmpty {
                messagesPayload.append(OpenAIChatPayload.Message(role: Self.systemRole, content: systemPrompt))
            }
            for message in request.messages {
                messagesPayload.append(
                    OpenAIChatPayload.Message(
                        role: Self.wireRole(for: message.role),
                        content: message.content
                    )
                )
            }

            let payload = OpenAIChatPayload(
                model: request.model.modelIdentifier,
                stream: true,
                messages: messagesPayload
            )
            urlRequest.httpBody = try JSONEncoder().encode(payload)

        case .anthropicMessages:
            urlRequest.setValue(apiKey, forHTTPHeaderField: Self.anthropicAPIKeyHeader)
            urlRequest.setValue(Self.anthropicVersionValue, forHTTPHeaderField: Self.anthropicVersionHeader)

            let messagesPayload = request.messages.map { message in
                AnthropicChatPayload.Message(
                    role: Self.wireRole(for: message.role),
                    content: message.content
                )
            }

            let payload = AnthropicChatPayload(
                model: request.model.modelIdentifier,
                maxTokens: Self.anthropicMaxTokens,
                stream: true,
                system: request.systemPrompt?.trimmedNonEmpty,
                messages: messagesPayload
            )
            urlRequest.httpBody = try JSONEncoder().encode(payload)
        }

        return urlRequest
    }

    private static func wireRole(for role: ConversationMessageRole) -> String {
        role == .user ? userRole : assistantRole
    }

    private static func mapStatusCodeToError(
        _ statusCode: Int,
        modelTitle: String,
        message: String
    ) -> LLMRuntimeError {
        switch statusCode {
        case HTTPStatus.unauthorized, HTTPStatus.forbidden:
            return .authenticationFailed(modelTitle: modelTitle, message: message)
        case HTTPStatus.paymentRequired, HTTPStatus.tooManyRequests:
            return .rateLimitedOrQuotaExhausted(statusCode: statusCode, message: message)
        case HTTPStatus.serverErrorRange:
            return .serverError(statusCode: statusCode, message: message)
        default:
            return .networkFailure(message: "HTTP \(statusCode): \(message)")
        }
    }

    // MARK: - Обработка HTTP-ошибок (4xx, 5xx)

    private func parseHTTPError(
        httpResponse: HTTPURLResponse,
        bytes: URLSession.AsyncBytes,
        modelTitle: String
    ) async throws -> LLMRuntimeError {
        var errorBody = ""
        var lineCount = 0

        do {
            for try await line in bytes.lines {
                if !errorBody.isEmpty {
                    errorBody.append("\n")
                }
                errorBody.append(line)
                lineCount += 1
                if lineCount >= Self.maxErrorLines || errorBody.count >= Self.maxErrorCharacters {
                    break
                }
            }
        } catch {
            // При ошибке чтения потока байт продолжаем с накопленным телом ответа
        }

        let extractedMessage = extractErrorMessage(from: errorBody)
        let message = extractedMessage ?? (errorBody.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode) : errorBody)
        return Self.mapStatusCodeToError(httpResponse.statusCode, modelTitle: modelTitle, message: message)
    }

    private func extractErrorMessage(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        if let errorDict = json[JSONKeys.error] as? [String: Any] {
            if let message = (errorDict[JSONKeys.message] as? String)?.trimmedNonEmpty {
                return message
            }
            if let detail = (errorDict[JSONKeys.detail] as? String)?.trimmedNonEmpty {
                return detail
            }
        }

        for key in [JSONKeys.message, JSONKeys.detail, JSONKeys.error] {
            if let value = (json[key] as? String)?.trimmedNonEmpty {
                return value
            }
        }

        return nil
    }
}

// MARK: - Внутренние DTO структуры сетевых тел запросов

nonisolated private struct OpenAIChatPayload: Encodable, Sendable {
    nonisolated struct Message: Encodable, Sendable {
        let role: String
        let content: String
    }

    let model: String
    let stream: Bool
    let messages: [Message]
}

nonisolated private struct AnthropicChatPayload: Encodable, Sendable {
    nonisolated struct Message: Encodable, Sendable {
        let role: String
        let content: String
    }

    let model: String
    let maxTokens: Int
    let stream: Bool
    let system: String?
    let messages: [Message]

    nonisolated enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case stream
        case system
        case messages
    }
}

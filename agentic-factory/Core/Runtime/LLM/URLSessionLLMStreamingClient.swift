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
                    let cleanKey = request.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanKey.isEmpty else {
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
                        throw LLMRuntimeError.networkFailure(message: "Invalid non-HTTP response from server.")
                    }

                    guard (200...299).contains(httpResponse.statusCode) else {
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
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix(commentPrefix) {
            return nil
        }

        // Извлекаем полезную нагрузку за префиксом "data:"
        let payload: String
        if trimmed.hasPrefix(sseDataPrefix) {
            let rawPayload = trimmed.dropFirst(sseDataPrefix.count)
            if rawPayload.hasPrefix(" ") {
                payload = String(rawPayload.dropFirst())
            } else {
                payload = String(rawPayload)
            }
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
        if let errorDict = json["error"] as? [String: Any] {
            let message = (errorDict["message"] as? String) ?? "Unknown LLM SSE stream error"
            let code = errorDict["code"] as? Int ?? 500
            if code == 401 || code == 403 {
                throw .authenticationFailed(modelTitle: "LLM", message: message)
            } else if code == 429 || code == 402 {
                throw .rateLimitedOrQuotaExhausted(statusCode: code, message: message)
            } else {
                throw .serverError(statusCode: code, message: message)
            }
        }

        if let type = json["type"] as? String, type == "error" {
            let message = (json["message"] as? String) ?? "Unknown Anthropic SSE stream error"
            throw .serverError(statusCode: 500, message: message)
        }

        switch wireProtocol {
        case .openAICompatible:
            if let choices = json["choices"] as? [[String: Any]], let firstChoice = choices.first {
                if let delta = firstChoice["delta"] as? [String: Any],
                   let content = delta["content"] as? String,
                   !content.isEmpty {
                    return content
                }
                if let message = firstChoice["message"] as? [String: Any],
                   let content = message["content"] as? String,
                   !content.isEmpty {
                    return content
                }
            }
            return nil

        case .anthropicMessages:
            if let delta = json["delta"] as? [String: Any],
               let text = delta["text"] as? String,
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
            if let systemPrompt = request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines),
               !systemPrompt.isEmpty {
                messagesPayload.append(OpenAIChatPayload.Message(role: Self.systemRole, content: systemPrompt))
            }
            for message in request.messages {
                let role = (message.role == .user) ? Self.userRole : Self.assistantRole
                messagesPayload.append(OpenAIChatPayload.Message(role: role, content: message.content))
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

            let cleanSystem = request.systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines)
            let systemPromptValue = (cleanSystem?.isEmpty == false) ? cleanSystem : nil

            let messagesPayload = request.messages.map { message in
                let role = (message.role == .user) ? Self.userRole : Self.assistantRole
                return AnthropicChatPayload.Message(role: role, content: message.content)
            }

            let payload = AnthropicChatPayload(
                model: request.model.modelIdentifier,
                maxTokens: Self.anthropicMaxTokens,
                stream: true,
                system: systemPromptValue,
                messages: messagesPayload
            )
            urlRequest.httpBody = try JSONEncoder().encode(payload)
        }

        return urlRequest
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

        let statusCode = httpResponse.statusCode
        switch statusCode {
        case 401, 403:
            return .authenticationFailed(modelTitle: modelTitle, message: message)
        case 402, 429:
            return .rateLimitedOrQuotaExhausted(statusCode: statusCode, message: message)
        case 500...599:
            return .serverError(statusCode: statusCode, message: message)
        default:
            return .networkFailure(message: "HTTP \(statusCode): \(message)")
        }
    }

    private func extractErrorMessage(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        if let errorDict = json["error"] as? [String: Any] {
            if let message = errorDict["message"] as? String, !message.isEmpty {
                return message
            }
            if let detail = errorDict["detail"] as? String, !detail.isEmpty {
                return detail
            }
        }

        if let message = json["message"] as? String, !message.isEmpty {
            return message
        }

        if let detail = json["detail"] as? String, !detail.isEmpty {
            return detail
        }

        if let errorString = json["error"] as? String, !errorString.isEmpty {
            return errorString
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

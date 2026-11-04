//
//  URLSessionLLMStreamingClient.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Сетевой потоковый клиент на базе URLSession.bytes с поддержкой протоколов SSE OpenAI-compatible и Anthropic Messages, включая потоковые вызовы инструментов (AC-3, AC-5, AC-6 / SRP / Sendable / Structured Concurrency)
//

import Foundation

/// Клиент потокового вывода ответов и вызовов инструментов LLM через URLSession SSE с поддержкой протоколов
/// OpenAI-compatible (`POST /v1/chat/completions`) и Anthropic (`POST /v1/messages`) (`AC-3`, `AC-5`).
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

    /// Запускает потоковый диалог с выбранной моделью LLM и возвращает асинхронный поток текстовых дельта-фрагментов.
    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let eventStream = streamChatEvents(request: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in eventStream {
                        if case let .textDelta(chunk) = event {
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

    /// Запускает потоковый диалог с поддержкой текстовых чанков (`.textDelta`) и вызовов инструментов (`.toolCall` — `AC-3`).
    public func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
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

                    var openAIAccumulator = OpenAIToolWireCodec.StreamAccumulator()
                    var anthropicAccumulator = AnthropicToolWireCodec.StreamAccumulator()

                    for try await line in bytes.lines {
                        try Task.checkCancellation()

                        guard let json = try Self.extractValidatedSSEJSON(line) else {
                            continue
                        }

                        let events: [LLMStreamEvent]
                        switch resolved.wireProtocol {
                        case .openAICompatible:
                            events = openAIAccumulator.consume(json: json)
                        case .anthropicMessages:
                            events = anthropicAccumulator.consume(json: json)
                        }

                        for event in events {
                            continuation.yield(event)
                        }
                    }

                    let trailingEvents: [LLMStreamEvent]
                    switch resolved.wireProtocol {
                    case .openAICompatible:
                        trailingEvents = openAIAccumulator.flushFinishedToolCalls()
                    case .anthropicMessages:
                        trailingEvents = anthropicAccumulator.flushFinishedToolCalls()
                    }

                    for event in trailingEvents {
                        continuation.yield(event)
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

    // MARK: - Статические парсеры SSE-строк (Unit-Testable Helpers)

    /// Разбирает одну входящую строку протокола SSE (`data: ...`), извлекая текстовый дельта-фрагмент (`AC-5`).
    nonisolated public static func parseSSEDataLine(
        _ line: String,
        wireProtocol: LLMWireProtocolKind
    ) throws(LLMRuntimeError) -> String? {
        guard let json = try extractValidatedSSEJSON(line) else {
            return nil
        }

        switch wireProtocol {
        case .openAICompatible:
            var accumulator = OpenAIToolWireCodec.StreamAccumulator()
            for event in accumulator.consume(json: json) {
                if case let .textDelta(text) = event {
                    return text
                }
            }
            return nil

        case .anthropicMessages:
            var accumulator = AnthropicToolWireCodec.StreamAccumulator()
            for event in accumulator.consume(json: json) {
                if case let .textDelta(text) = event {
                    return text
                }
            }
            return nil
        }
    }

    /// Проверяет и декодирует JSON-словарь из одной строки SSE `data: ...`, выбрасывая типизированную ошибку при `error` в потоке.
    nonisolated public static func extractValidatedSSEJSON(
        _ line: String
    ) throws(LLMRuntimeError) -> [String: Any]? {
        guard let trimmed = line.trimmedNonEmpty, !trimmed.hasPrefix(commentPrefix) else {
            return nil
        }

        let payload: String
        if trimmed.hasPrefix(sseDataPrefix) {
            let rawPayload = trimmed.dropFirst(sseDataPrefix.count)
            payload = rawPayload.hasPrefix(" ") ? String(rawPayload.dropFirst()) : String(rawPayload)
        } else if trimmed.hasPrefix(sseEventPrefix) {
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

        if let errorDict = json[JSONKeys.error] as? [String: Any] {
            let message = (errorDict[JSONKeys.message] as? String) ?? unknownOpenAISSEErrorMessage
            let code = (errorDict[JSONKeys.code] as? Int) ?? HTTPStatus.defaultServerError
            throw mapStatusCodeToError(code, modelTitle: defaultStreamErrorModelTitle, message: message)
        }

        if let type = json[JSONKeys.type] as? String, type == JSONKeys.error {
            let message = (json[JSONKeys.message] as? String) ?? unknownAnthropicSSEErrorMessage
            throw .serverError(statusCode: HTTPStatus.defaultServerError, message: message)
        }

        return json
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
            urlRequest.httpBody = try OpenAIToolWireCodec.encodeRequestBody(for: request)

        case .anthropicMessages:
            urlRequest.setValue(apiKey, forHTTPHeaderField: Self.anthropicAPIKeyHeader)
            urlRequest.setValue(Self.anthropicVersionValue, forHTTPHeaderField: Self.anthropicVersionHeader)
            urlRequest.httpBody = try AnthropicToolWireCodec.encodeRequestBody(
                for: request,
                maxTokens: Self.anthropicMaxTokens
            )
        }

        return urlRequest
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
        } catch {}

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

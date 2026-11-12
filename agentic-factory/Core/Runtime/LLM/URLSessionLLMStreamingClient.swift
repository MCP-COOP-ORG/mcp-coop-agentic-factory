//
//  URLSessionLLMStreamingClient.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Сетевой потоковый клиент на базе URLSession.bytes с поддержкой протоколов SSE OpenAI-compatible и Anthropic Messages, включая потоковые вызовы инструментов (AC-3, AC-5, AC-6 / SRP / DRY / Sendable / Structured Concurrency)
//

import Foundation

/// Клиент потокового вывода ответов и вызовов инструментов LLM через URLSession SSE с поддержкой протоколов
/// OpenAI-compatible (`POST /v1/chat/completions`) и Anthropic (`POST /v1/messages`) (`AC-3`, `AC-5`).
nonisolated public struct URLSessionLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    // MARK: - Системные константы протокола SSE (Zero Magic Numbers & Strings)

    private static let anthropicMaxTokens = 8192
    private static let sseDataPrefix = "data:"
    private static let sseEventPrefix = "event:"
    private static let commentPrefix = ":"
    private static let sseDoneMarker = "[DONE]"

    private static let defaultStreamErrorModelTitle = "LLM"
    private static let unknownOpenAISSEErrorMessage = "Unknown LLM SSE stream error"
    private static let unknownAnthropicSSEErrorMessage = "Unknown Anthropic SSE stream error"

    private enum JSONKeys {
        static let error = "error"
        static let message = "message"
        static let code = "code"
        static let type = "type"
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
                        throw LLMRuntimeError.networkFailure(message: LLMHTTPWireTokens.nonHTTPResponseErrorMessage)
                    }

                    guard LLMHTTPErrorMapper.isSuccessStatusCode(httpResponse.statusCode) else {
                        throw await LLMHTTPErrorMapper.parseStreamingHTTPError(
                            httpResponse: httpResponse,
                            bytes: bytes,
                            modelTitle: request.model.title
                        )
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
            payload = rawPayload.hasPrefix(AgentToolTokens.singleSpaceString)
                ? String(rawPayload.dropFirst())
                : String(rawPayload)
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
            let code = (errorDict[JSONKeys.code] as? Int) ?? LLMHTTPWireTokens.defaultServerErrorStatusCode
            throw LLMHTTPErrorMapper.mapStatusCodeToError(
                code,
                modelTitle: defaultStreamErrorModelTitle,
                message: message
            )
        }

        if let type = json[JSONKeys.type] as? String, type == JSONKeys.error {
            let message = (json[JSONKeys.message] as? String) ?? unknownAnthropicSSEErrorMessage
            throw .serverError(statusCode: LLMHTTPWireTokens.defaultServerErrorStatusCode, message: message)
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
        urlRequest.httpMethod = LLMHTTPWireTokens.httpPostMethod
        urlRequest.setValue(LLMHTTPWireTokens.applicationJsonValue, forHTTPHeaderField: LLMHTTPWireTokens.contentTypeHeader)
        urlRequest.setValue(LLMHTTPWireTokens.textEventStreamValue, forHTTPHeaderField: LLMHTTPWireTokens.acceptHeader)

        switch resolved.wireProtocol {
        case .openAICompatible:
            urlRequest.setValue(
                "\(LLMHTTPWireTokens.bearerPrefix)\(apiKey)",
                forHTTPHeaderField: LLMHTTPWireTokens.authorizationHeader
            )
            if request.model.provider.localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword) {
                urlRequest.setValue(LLMHTTPWireTokens.openRouterRefererValue, forHTTPHeaderField: LLMHTTPWireTokens.refererHeader)
                urlRequest.setValue(LLMHTTPWireTokens.openRouterTitleValue, forHTTPHeaderField: LLMHTTPWireTokens.titleHeader)
            }
            urlRequest.httpBody = try OpenAIToolWireCodec.encodeRequestBody(for: request)

        case .anthropicMessages:
            urlRequest.setValue(apiKey, forHTTPHeaderField: LLMHTTPWireTokens.anthropicAPIKeyHeader)
            urlRequest.setValue(LLMHTTPWireTokens.anthropicVersionValue, forHTTPHeaderField: LLMHTTPWireTokens.anthropicVersionHeader)
            urlRequest.httpBody = try AnthropicToolWireCodec.encodeRequestBody(
                for: request,
                maxTokens: Self.anthropicMaxTokens
            )
        }

        return urlRequest
    }
}

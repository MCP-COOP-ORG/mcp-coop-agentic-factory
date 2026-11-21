// ABOUTME: EngineRuntime/LLM/URLSessionLLMStreamingClient.swift
// ROLE: Потоковый сетевой клиент на базе URLSession.bytes для SSE-протоколов OpenAI-compatible и Anthropic Messages.
// BOUNDARIES: Запрещены логика ретраев/фолбэка моделей, хранение истории чата и зависимость от UI/AppStrings.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

package import Domain
package import Foundation

/// Клиент потокового вывода ответов и вызовов инструментов LLM через `URLSession.bytes` SSE.
package struct URLSessionLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    private enum Tokens {
        static let anthropicMaxTokens = 8192
        static let sseDataPrefix = "data:"
        static let sseEventPrefix = "event:"
        static let commentPrefix = ":"
        static let sseDoneMarker = "[DONE]"
        static let defaultStreamErrorModelTitle = "LLM"
        static let unknownOpenAISSEErrorMessage = "Unknown LLM SSE stream error"
        static let unknownAnthropicSSEErrorMessage = "Unknown Anthropic SSE stream error"
    }

    /// Стандартный таймаут ожидания первого ответа/чанка от LLM-провайдера до переключения на fallback-модель.
    package static let defaultRequestTimeoutSeconds: TimeInterval = 30

    private enum JSONKeys {
        static let error = "error"
        static let message = "message"
        static let code = "code"
        static let type = "type"
    }

    private let session: URLSession
    private let requestTimeoutInterval: TimeInterval
    private let onRateLimitSnapshot: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)?

    package init(
        session: URLSession = .shared,
        requestTimeoutInterval: TimeInterval = URLSessionLLMStreamingClient.defaultRequestTimeoutSeconds,
        onRateLimitSnapshot: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)? = nil
    ) {
        self.session = session
        self.requestTimeoutInterval = max(1, requestTimeoutInterval)
        self.onRateLimitSnapshot = onRateLimitSnapshot
    }

    /// Запускает потоковый диалог и возвращает асинхронный поток текстовых дельта-фрагментов.
    package func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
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

    /// Запускает потоковый диалог с поддержкой `.textDelta`, `.toolCall` и `.usage`.
    package func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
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

                    let modelKey = LLMModelCapabilitiesTokens.makeModelKey(
                        provider: request.model.provider,
                        modelID: request.model.modelIdentifier
                    )
                    if let rateLimitSnapshot = LLMHTTPErrorMapper.extractRateLimitSnapshot(
                        from: httpResponse,
                        modelKey: modelKey
                    ) {
                        onRateLimitSnapshot?(rateLimitSnapshot)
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

                        let events: [LLMStreamEvent] = switch resolved.wireProtocol {
                        case .openAICompatible:
                            openAIAccumulator.consume(json: json)
                        case .anthropicMessages:
                            anthropicAccumulator.consume(json: json)
                        }

                        for event in events {
                            continuation.yield(event)
                        }
                    }

                    let trailingEvents: [LLMStreamEvent] = switch resolved.wireProtocol {
                    case .openAICompatible:
                        openAIAccumulator.flushFinishedToolCalls()
                    case .anthropicMessages:
                        anthropicAccumulator.flushFinishedToolCalls()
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

    /// Разбирает одну входящую строку протокола SSE (`data: ...`), извлекая текстовый дельта-фрагмент.
    package static func parseSSEDataLine(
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

    /// Проверяет и декодирует JSON-словарь из одной строки SSE `data: ...`, выбрасывая ошибку при `error` в потоке.
    package static func extractValidatedSSEJSON(
        _ line: String
    ) throws(LLMRuntimeError) -> [String: Any]? {
        guard let trimmed = line.trimmedNonEmpty, !trimmed.hasPrefix(Tokens.commentPrefix) else {
            return nil
        }

        let payload: String
        if trimmed.hasPrefix(Tokens.sseDataPrefix) {
            let rawPayload = trimmed.dropFirst(Tokens.sseDataPrefix.count)
            payload = rawPayload.hasPrefix(AgentToolTokens.singleSpaceString)
                ? String(rawPayload.dropFirst())
                : String(rawPayload)
        } else if trimmed.hasPrefix(Tokens.sseEventPrefix) {
            return nil
        } else {
            payload = trimmed
        }

        if payload == Tokens.sseDoneMarker || payload.isEmpty {
            return nil
        }

        guard let data = payload.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        if let errorDict = json[JSONKeys.error] as? [String: Any] {
            let message = (errorDict[JSONKeys.message] as? String) ?? Tokens.unknownOpenAISSEErrorMessage
            let code = (errorDict[JSONKeys.code] as? Int) ?? LLMHTTPWireTokens.defaultServerErrorStatusCode
            throw LLMHTTPErrorMapper.mapStatusCodeToError(
                code,
                modelTitle: Tokens.defaultStreamErrorModelTitle,
                message: message
            )
        }

        if let type = json[JSONKeys.type] as? String, type == JSONKeys.error {
            let message = (json[JSONKeys.message] as? String) ?? Tokens.unknownAnthropicSSEErrorMessage
            throw .serverError(statusCode: LLMHTTPWireTokens.defaultServerErrorStatusCode, message: message)
        }

        return json
    }

    package func buildURLRequest(
        request: LLMChatRequest,
        apiKey: String,
        resolved: (endpointURL: URL, wireProtocol: LLMWireProtocolKind)
    ) throws -> URLRequest {
        var urlRequest = URLRequest(url: resolved.endpointURL, timeoutInterval: requestTimeoutInterval)
        urlRequest.httpMethod = LLMHTTPWireTokens.httpPostMethod
        urlRequest.setValue(
            LLMHTTPWireTokens.applicationJsonValue,
            forHTTPHeaderField: LLMHTTPWireTokens.contentTypeHeader
        )
        urlRequest.setValue(LLMHTTPWireTokens.textEventStreamValue, forHTTPHeaderField: LLMHTTPWireTokens.acceptHeader)

        switch resolved.wireProtocol {
        case .openAICompatible:
            urlRequest.setValue(
                "\(LLMHTTPWireTokens.bearerPrefix)\(apiKey)",
                forHTTPHeaderField: LLMHTTPWireTokens.authorizationHeader
            )
            if request.model.provider.localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword) {
                urlRequest.setValue(
                    LLMHTTPWireTokens.openRouterRefererValue,
                    forHTTPHeaderField: LLMHTTPWireTokens.refererHeader
                )
                urlRequest.setValue(
                    LLMHTTPWireTokens.openRouterTitleValue,
                    forHTTPHeaderField: LLMHTTPWireTokens.titleHeader
                )
            }
            urlRequest.httpBody = try OpenAIToolWireCodec.encodeRequestBody(for: request)

        case .anthropicMessages:
            urlRequest.setValue(apiKey, forHTTPHeaderField: LLMHTTPWireTokens.anthropicAPIKeyHeader)
            urlRequest.setValue(
                LLMHTTPWireTokens.anthropicVersionValue,
                forHTTPHeaderField: LLMHTTPWireTokens.anthropicVersionHeader
            )
            urlRequest.httpBody = try AnthropicToolWireCodec.encodeRequestBody(
                for: request,
                maxTokens: Tokens.anthropicMaxTokens
            )
        }

        return urlRequest
    }
}

// ABOUTME: EngineRuntime/LLM/LLMHTTPErrorMapper.swift
// ROLE: Единый маппер HTTP-статусов, заголовков Retry-After и JSON-ошибок провайдеров LLM для SSE и Decisions API.
// BOUNDARIES: Запрещены запуск сетевых запросов, хранение состояния и зависимость от UI/AppStrings.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.5)

package import Domain
package import Foundation

/// Общий реестр HTTP-методов, заголовков и лимитов чтения тела ошибок между клиентами LLM.
package enum LLMHTTPWireTokens: Sendable {
    package static let httpPostMethod = "POST"
    package static let contentTypeHeader = "Content-Type"
    package static let acceptHeader = "Accept"
    package static let authorizationHeader = "Authorization"
    package static let googleAPIKeyHeader = "x-goog-api-key"
    package static let anthropicAPIKeyHeader = "x-api-key"
    package static let anthropicVersionHeader = "anthropic-version"
    package static let refererHeader = "HTTP-Referer"
    package static let titleHeader = "X-Title"
    package static let retryAfterHeader = "Retry-After"

    package static let applicationJsonValue = "application/json"
    package static let textEventStreamValue = "text/event-stream"
    package static let bearerPrefix = "Bearer "
    package static let anthropicVersionValue = "2023-06-01"
    package static let openRouterRefererValue = "https://mcp-coop.org"
    package static let openRouterTitleValue = "MCP Coop Agentic Factory"
    package static let openRouterProviderKeyword = "openrouter"

    package static let nonHTTPResponseErrorMessage = "Invalid non-HTTP response from server."
    package static let maxErrorLines = 20
    package static let maxErrorCharacters = 4096
    package static let defaultServerErrorStatusCode = 500
}

/// Статический сервис валидации HTTP-ответов и извлечения диагностических сообщений провайдеров LLM.
package enum LLMHTTPErrorMapper: Sendable {
    private enum JSONKeys {
        static let error = "error"
        static let message = "message"
        static let detail = "detail"
        static let code = "code"
        static let status = "status"
    }

    private enum HTTPStatus {
        static let successRange = 200...299
        static let unauthorized = 401
        static let paymentRequired = 402
        static let forbidden = 403
        static let tooManyRequests = 429
        static let serverErrorRange = 500...599
    }

    private enum Formatting {
        static let newline = "\n"
        static let retryAfterPrefix = " (Retry-After: "
        static let retryAfterSuffix = "s)"
        static let codePrefix = " ["
        static let codeSuffix = "]"
        static let genericHTTPPrefix = "HTTP "
        static let genericHTTPSeparator = ": "
    }

    /// Проверяет принадлежность кода ответа диапазону успешных статусов `200...299`.
    package static func isSuccessStatusCode(_ statusCode: Int) -> Bool {
        HTTPStatus.successRange.contains(statusCode)
    }

    /// Проверяет `URLResponse` и выбрасывает типизированный `LLMRuntimeError`, если ответ не является `HTTP 2xx`.
    package static func validateHTTPResponse(
        _ response: URLResponse,
        data: Data,
        modelTitle: String
    ) throws(LLMRuntimeError) -> HTTPURLResponse {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw .networkFailure(message: LLMHTTPWireTokens.nonHTTPResponseErrorMessage)
        }
        guard isSuccessStatusCode(httpResponse.statusCode) else {
            throw mapHTTPError(httpResponse: httpResponse, bodyData: data, modelTitle: modelTitle)
        }
        return httpResponse
    }

    /// Асинхронно вычитывает ограниченное тело ошибки из `URLSession.AsyncBytes` и маппит статус в `LLMRuntimeError`.
    package static func parseStreamingHTTPError(
        httpResponse: HTTPURLResponse,
        bytes: URLSession.AsyncBytes,
        modelTitle: String
    ) async -> LLMRuntimeError {
        var errorBody = ""
        var lineCount = 0

        do {
            for try await line in bytes.lines {
                if !errorBody.isEmpty {
                    errorBody.append(Formatting.newline)
                }
                errorBody.append(line)
                lineCount += 1
                if lineCount >= LLMHTTPWireTokens.maxErrorLines
                    || errorBody.count >= LLMHTTPWireTokens.maxErrorCharacters {
                    break
                }
            }
        } catch {}

        return mapHTTPError(httpResponse: httpResponse, bodyText: errorBody, modelTitle: modelTitle)
    }

    /// Преобразует неуспешный `HTTPURLResponse` и сырые байты тела в типизированный `LLMRuntimeError`.
    package static func mapHTTPError(
        httpResponse: HTTPURLResponse,
        bodyData: Data,
        modelTitle: String
    ) -> LLMRuntimeError {
        let rawText = String(data: bodyData, encoding: .utf8) ?? ""
        let boundedText = rawText.count > LLMHTTPWireTokens.maxErrorCharacters
            ? String(rawText.prefix(LLMHTTPWireTokens.maxErrorCharacters))
            : rawText
        return mapHTTPError(httpResponse: httpResponse, bodyText: boundedText, modelTitle: modelTitle)
    }

    /// Преобразует неуспешный `HTTPURLResponse` и текстовый сниппет тела в типизированный `LLMRuntimeError`.
    package static func mapHTTPError(
        httpResponse: HTTPURLResponse,
        bodyText: String,
        modelTitle: String
    ) -> LLMRuntimeError {
        let trimmedBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let extracted = extractErrorMessage(from: trimmedBody)
        var message = extracted ?? (trimmedBody.isEmpty
            ? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            : trimmedBody)

        if httpResponse.statusCode == HTTPStatus.tooManyRequests,
           let retryAfter = extractRetryAfterSeconds(from: httpResponse),
           !message.contains(LLMHTTPWireTokens.retryAfterHeader) {
            message += "\(Formatting.retryAfterPrefix)\(retryAfter)\(Formatting.retryAfterSuffix)"
        }

        return mapStatusCodeToError(httpResponse.statusCode, modelTitle: modelTitle, message: message)
    }

    /// Сопоставляет числовой HTTP-код и сообщение с доменным перечислением `LLMRuntimeError`.
    package static func mapStatusCodeToError(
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
            return .networkFailure(message: "\(Formatting.genericHTTPPrefix)\(statusCode)\(Formatting.genericHTTPSeparator)\(message)")
        }
    }

    /// Извлекает структурированное описание ошибки (`error.message`, `error.detail`, `error.code` или массив ошибок Google API).
    package static func extractErrorMessage(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        if let dict = jsonObject as? [String: Any] {
            return extractErrorMessage(fromDictionary: dict)
        }

        if let array = jsonObject as? [[String: Any]] {
            for element in array {
                if let extracted = extractErrorMessage(fromDictionary: element) {
                    return extracted
                }
            }
        }

        return nil
    }

    /// Извлекает целочисленное значение заголовка `Retry-After` (в секундах) при ответе `429`.
    package static func extractRetryAfterSeconds(from httpResponse: HTTPURLResponse) -> Int? {
        guard let rawValue = httpResponse.value(forHTTPHeaderField: LLMHTTPWireTokens.retryAfterHeader)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let seconds = Int(rawValue),
              seconds > 0 else {
            return nil
        }
        return seconds
    }

    private static func extractErrorMessage(fromDictionary json: [String: Any]) -> String? {
        if let errorDict = json[JSONKeys.error] as? [String: Any] {
            let primary = (errorDict[JSONKeys.message] as? String)?.trimmedNonEmpty
                ?? (errorDict[JSONKeys.detail] as? String)?.trimmedNonEmpty
            if let primary {
                if let statusToken = (errorDict[JSONKeys.status] as? String)?.trimmedNonEmpty,
                   !primary.contains(statusToken) {
                    return "\(primary)\(Formatting.codePrefix)\(statusToken)\(Formatting.codeSuffix)"
                }
                if let codeString = (errorDict[JSONKeys.code] as? String)?.trimmedNonEmpty,
                   !primary.contains(codeString) {
                    return "\(primary)\(Formatting.codePrefix)\(codeString)\(Formatting.codeSuffix)"
                }
                return primary
            }
            if let codeNumber = errorDict[JSONKeys.code] as? NSNumber {
                return "\(JSONKeys.error)\(Formatting.codePrefix)\(codeNumber.stringValue)\(Formatting.codeSuffix)"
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

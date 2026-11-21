// ABOUTME: EngineRuntime/LLM/LLMHTTPErrorMapper.swift
// ROLE: Единый маппер HTTP-статусов, заголовков Retry-After и JSON-ошибок провайдеров LLM для SSE и Decisions API.
// BOUNDARIES: Запрещены запуск сетевых запросов, хранение состояния и зависимость от UI/AppStrings.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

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

/// Типизированные HTTP-заголовки квот и лимитов провайдеров (OpenAI, OpenRouter, DeepSeek, Anthropic).
package enum LLMRateLimitHeaderTokens: Sendable {
    package static let xRateLimitRequestsLimit = "x-ratelimit-limit-requests"
    package static let xRateLimitRequestsRemaining = "x-ratelimit-remaining-requests"
    package static let xRateLimitRequestsReset = "x-ratelimit-reset-requests"
    package static let xRateLimitTokensLimit = "x-ratelimit-limit-tokens"
    package static let xRateLimitTokensRemaining = "x-ratelimit-remaining-tokens"
    package static let xRateLimitTokensReset = "x-ratelimit-reset-tokens"

    package static let anthropicRequestsLimit = "anthropic-ratelimit-requests-limit"
    package static let anthropicRequestsRemaining = "anthropic-ratelimit-requests-remaining"
    package static let anthropicRequestsReset = "anthropic-ratelimit-requests-reset"
    package static let anthropicTokensLimit = "anthropic-ratelimit-tokens-limit"
    package static let anthropicTokensRemaining = "anthropic-ratelimit-tokens-remaining"
    package static let anthropicTokensReset = "anthropic-ratelimit-tokens-reset"

    package static let millisecondsUnitSuffix = "ms"
    package static let secondsUnitSuffix = "s"
    package static let minutesUnitSuffix = "m"
    package static let hoursUnitSuffix = "h"
    package static let secondsPerMinute: Double = 60.0
    package static let secondsPerHour: Double = 3600.0
    package static let millisecondsPerSecond: Double = 1000.0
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
        static let successRange = 200 ... 299
        static let unauthorized = 401
        static let paymentRequired = 402
        static let forbidden = 403
        static let tooManyRequests = 429
        static let serverErrorRange = 500 ... 599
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
            .authenticationFailed(modelTitle: modelTitle, message: message)
        case HTTPStatus.paymentRequired, HTTPStatus.tooManyRequests:
            .rateLimitedOrQuotaExhausted(statusCode: statusCode, message: message)
        case HTTPStatus.serverErrorRange:
            .serverError(statusCode: statusCode, message: message)
        default:
            .networkFailure(
                message: "\(Formatting.genericHTTPPrefix)\(statusCode)\(Formatting.genericHTTPSeparator)\(message)"
            )
        }
    }

    /// Извлекает структурированное описание ошибки (`error.message`, `error.detail`, `error.code` или массив ошибок
    /// Google API).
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

    /// Извлекает снимок live rate-limit квот из стандартных HTTP-заголовков провайдера.
    package static func extractRateLimitSnapshot(
        from httpResponse: HTTPURLResponse,
        modelKey: String,
        now: Date = Date()
    ) -> LLMProviderRateLimitSnapshot? {
        let requestsLimit = firstIntHeader(
            in: httpResponse,
            fields: [LLMRateLimitHeaderTokens.xRateLimitRequestsLimit, LLMRateLimitHeaderTokens.anthropicRequestsLimit]
        )
        let requestsRemaining = firstIntHeader(
            in: httpResponse,
            fields: [
                LLMRateLimitHeaderTokens.xRateLimitRequestsRemaining,
                LLMRateLimitHeaderTokens.anthropicRequestsRemaining
            ]
        )
        let requestsResetAt = firstResetDateHeader(
            in: httpResponse,
            fields: [LLMRateLimitHeaderTokens.xRateLimitRequestsReset, LLMRateLimitHeaderTokens.anthropicRequestsReset],
            now: now
        )
        let tokensLimit = firstIntHeader(
            in: httpResponse,
            fields: [LLMRateLimitHeaderTokens.xRateLimitTokensLimit, LLMRateLimitHeaderTokens.anthropicTokensLimit]
        )
        let tokensRemaining = firstIntHeader(
            in: httpResponse,
            fields: [
                LLMRateLimitHeaderTokens.xRateLimitTokensRemaining,
                LLMRateLimitHeaderTokens.anthropicTokensRemaining
            ]
        )
        let tokensResetAt = firstResetDateHeader(
            in: httpResponse,
            fields: [LLMRateLimitHeaderTokens.xRateLimitTokensReset, LLMRateLimitHeaderTokens.anthropicTokensReset],
            now: now
        )

        let is429 = httpResponse.statusCode == HTTPStatus.tooManyRequests
        let retryAfterSeconds = is429 ? extractRetryAfterSeconds(from: httpResponse) : nil
        let cooldownUntil = retryAfterSeconds.map { now.addingTimeInterval(TimeInterval($0)) }

        let hasAnyQuotaHeader = requestsLimit != nil
            || requestsRemaining != nil
            || tokensLimit != nil
            || tokensRemaining != nil
            || is429

        guard hasAnyQuotaHeader else { return nil }

        return LLMProviderRateLimitSnapshot(
            modelKey: modelKey,
            updatedAt: now,
            requestsLimit: requestsLimit,
            requestsRemaining: requestsRemaining,
            requestsResetAt: requestsResetAt,
            tokensLimit: tokensLimit,
            tokensRemaining: tokensRemaining,
            tokensResetAt: tokensResetAt,
            cooldownUntil: cooldownUntil,
            isRateLimited429: is429,
            failoverCount: 0,
            source: .providerHTTPHeaders
        )
    }

    private static func firstIntHeader(in response: HTTPURLResponse, fields: [String]) -> Int? {
        for field in fields {
            if let raw = response.value(forHTTPHeaderField: field)?.trimmingCharacters(in: .whitespacesAndNewlines),
               let value = Int(raw) {
                return value
            }
        }
        return nil
    }

    private static func firstResetDateHeader(in response: HTTPURLResponse, fields: [String], now: Date) -> Date? {
        for field in fields {
            guard let raw = response.value(forHTTPHeaderField: field)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                continue
            }
            if let isoDate = ISO8601DateFormatter().date(from: raw) {
                return isoDate
            }
            if let durationSeconds = parseDurationSeconds(raw) {
                return now.addingTimeInterval(durationSeconds)
            }
        }
        return nil
    }

    private static func parseDurationSeconds(_ raw: String) -> TimeInterval? {
        let trimmed = raw.lowercased()
        if let numeric = TimeInterval(trimmed) {
            return max(0, numeric)
        }
        if trimmed.hasSuffix(LLMRateLimitHeaderTokens.millisecondsUnitSuffix),
           let ms = Double(trimmed.dropLast(LLMRateLimitHeaderTokens.millisecondsUnitSuffix.count)) {
            return max(0, ms / LLMRateLimitHeaderTokens.millisecondsPerSecond)
        }
        if trimmed.hasSuffix(LLMRateLimitHeaderTokens.secondsUnitSuffix),
           let sec = Double(trimmed.dropLast(LLMRateLimitHeaderTokens.secondsUnitSuffix.count)) {
            return max(0, sec)
        }
        if trimmed.hasSuffix(LLMRateLimitHeaderTokens.minutesUnitSuffix),
           let minVal = Double(trimmed.dropLast(LLMRateLimitHeaderTokens.minutesUnitSuffix.count)) {
            return max(0, minVal * LLMRateLimitHeaderTokens.secondsPerMinute)
        }
        if trimmed.hasSuffix(LLMRateLimitHeaderTokens.hoursUnitSuffix),
           let hrVal = Double(trimmed.dropLast(LLMRateLimitHeaderTokens.hoursUnitSuffix.count)) {
            return max(0, hrVal * LLMRateLimitHeaderTokens.secondsPerHour)
        }
        return nil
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

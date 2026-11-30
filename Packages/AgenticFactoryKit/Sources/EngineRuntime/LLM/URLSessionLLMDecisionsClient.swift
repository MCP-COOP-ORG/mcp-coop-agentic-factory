// ABOUTME: EngineRuntime/LLM/URLSessionLLMDecisionsClient.swift
// ROLE: Сетевой клиент негенеративного System One Decisions API для диалектов Google Gemini и OpenRouter.
// BOUNDARIES: Nonisolated Sendable-клиент; запрещены потоковый SSE, логика ретраев/ротации моделей и зависимость от UI/AppStrings.
// CONTEXT: Реализует LLMDecisionsClientProtocol поверх URLSession, опираясь на DecisionsWireCodec и LLMHTTPErrorMapper для DecisionsChainExecutor.

package import Domain
package import Foundation

/// Сетевой клиент выполнения одиночных негенеративных запросов `Decisions API` (`0` выходных токенов).
package struct URLSessionLLMDecisionsClient: LLMDecisionsClientProtocol, Sendable {
    private let session: URLSession

    package init(session: URLSession = .shared) {
        self.session = session
    }

    /// Выполняет POST-запрос к `Decisions API`, валидирует статус через `LLMHTTPErrorMapper` и декодирует ответы через
    /// `DecisionsWireCodec`.
    package func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        try Task.checkCancellation()

        guard let cleanKey = request.apiKey.trimmedNonEmpty else {
            throw LLMRuntimeError.missingAPIKey(modelTitle: request.model.title)
        }

        let resolved = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(
            provider: request.model.provider
        )
        let urlRequest = try Self.buildURLRequest(
            for: request,
            apiKey: cleanKey,
            resolved: resolved
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            if Task.isCancelled || LLMModelFailoverChainRunner.isCancellationError(error) {
                throw CancellationError()
            }
            if let llmError = error as? LLMRuntimeError {
                throw llmError
            }
            throw LLMRuntimeError.networkFailure(message: error.localizedDescription)
        }

        _ = try LLMHTTPErrorMapper.validateHTTPResponse(
            response,
            data: data,
            modelTitle: request.model.title
        )

        return try DecisionsWireCodec.decodeResponse(
            from: data,
            requestedQuestions: request.questions,
            modelTitle: request.model.title
        )
    }

    /// Собирает типизированный `URLRequest` для выбранного диалекта `Decisions API` (`Google Gemini` vs `OpenRouter
    /// System One`).
    package static func buildURLRequest(
        for request: LLMDecisionsRequest,
        apiKey: String,
        resolved: (endpointURL: URL, dialect: LLMDecisionsDialectKind)
    ) throws -> URLRequest {
        var urlRequest = URLRequest(url: resolved.endpointURL)
        urlRequest.httpMethod = LLMHTTPWireTokens.httpPostMethod
        urlRequest.setValue(
            LLMHTTPWireTokens.applicationJsonValue,
            forHTTPHeaderField: LLMHTTPWireTokens.contentTypeHeader
        )
        urlRequest.setValue(
            LLMHTTPWireTokens.applicationJsonValue,
            forHTTPHeaderField: LLMHTTPWireTokens.acceptHeader
        )

        switch resolved.dialect {
        case .googleGemini:
            urlRequest.setValue(apiKey, forHTTPHeaderField: LLMHTTPWireTokens.googleAPIKeyHeader)

        case .openRouterSystemOne:
            urlRequest.setValue(
                "\(LLMHTTPWireTokens.bearerPrefix)\(apiKey)",
                forHTTPHeaderField: LLMHTTPWireTokens.authorizationHeader
            )
            let isOpenRouter = request.model.provider
                .localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword)
                ||
                (resolved.endpointURL.host?
                    .localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword) == true)
            if isOpenRouter {
                urlRequest.setValue(
                    LLMHTTPWireTokens.openRouterRefererValue,
                    forHTTPHeaderField: LLMHTTPWireTokens.refererHeader
                )
                urlRequest.setValue(
                    LLMHTTPWireTokens.openRouterTitleValue,
                    forHTTPHeaderField: LLMHTTPWireTokens.titleHeader
                )
            }
        }

        urlRequest.httpBody = try DecisionsWireCodec.encodeRequestBody(
            for: request,
            dialect: resolved.dialect
        )
        return urlRequest
    }
}

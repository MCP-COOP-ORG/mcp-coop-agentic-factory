//
//  URLSessionLLMDecisionsClient.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Сетевой клиент негенеративного System One Decisions API на базе URLSession.data(for:) с автоматическим переключением заголовков и схемы между Google Gemini (/v1beta/decisions) и OpenRouter (/api/alpha/decisions) (SDD con-runtime-decisions-api AC-1 / SRP / DRY / Sendable)
//

import Foundation

/// Сетевой клиент выполнения одиночных негенеративных запросов `Decisions API` (`0` выходных токенов, без потокового SSE — `AC-1`).
nonisolated public struct URLSessionLLMDecisionsClient: LLMDecisionsClientProtocol, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Выполняет одиночный POST-запрос к `Decisions API`, проверяет HTTP-статус через `LLMHTTPErrorMapper` и декодирует калиброванные ответы через `DecisionsWireCodec`.
    public func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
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
            if Task.isCancelled || CognitiveNodeChainExecutor.isCancellationError(error) {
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

    /// Собирает типизированный `URLRequest` для выбранного диалекта `Decisions API` (`Google Gemini` vs `OpenRouter System One`).
    public static func buildURLRequest(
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
            let isOpenRouter = request.model.provider.localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword)
                || (resolved.endpointURL.host?.localizedCaseInsensitiveContains(LLMHTTPWireTokens.openRouterProviderKeyword) == true)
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

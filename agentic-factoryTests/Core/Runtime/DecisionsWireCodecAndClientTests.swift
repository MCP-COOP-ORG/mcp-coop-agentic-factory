//
//  DecisionsWireCodecAndClientTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты резолвера эндпоинтов, двухдиалектного кодека DecisionsWireCodec, клиента URLSessionLLMDecisionsClient, маппера LLMHTTPErrorMapper и исполнителя фолбэк-цепочек DecisionsChainExecutor (con-runtime-decisions-api AC-1, AC-8 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Потокобезопасный мок `LLMDecisionsClientProtocol` для проверки ротации цепочки, кулдаунов 429, таймаутов и телеметрии в `DecisionsChainExecutor`.
nonisolated private final class MockDecisionsTransportClient: LLMDecisionsClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMDecisionsRequest] = []
        var handlers: [@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse] = []
    }

    private let state = Mutex(State())

    var recordedRequests: [LLMDecisionsRequest] {
        state.withLock { $0.recordedRequests }
    }

    func enqueue(_ handler: @escaping @Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse) {
        state.withLock { $0.handlers.append(handler) }
    }

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        let handler = state.withLock { state -> (@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse)? in
            state.recordedRequests.append(request)
            guard !state.handlers.isEmpty else { return nil }
            return state.handlers.removeFirst()
        }
        guard let handler else {
            return LLMDecisionsResponse(answers: [:], usage: LLMTokenUsage(inputTokens: 10, outputTokens: 0))
        }
        return try await handler(request)
    }
}

@Suite("DecisionsWireCodec, Client, ErrorMapper & ChainExecutor SDD Tests (AC-1, AC-8)")
struct DecisionsWireCodecAndClientTests {
    private enum Tokens {
        static let googleProvider = "Google"
        static let geminiProvider = "gemini"
        static let googleGeminiProvider = "Google Gemini"
        static let openRouterProvider = "OpenRouter"
        static let customGoogleBaseURL = "https://generativelanguage.googleapis.com"
        static let customGatewayV1URL = "https://gateway.example.com/v1"
        static let customGatewayExpectedURL = "https://gateway.example.com/v1/decisions"
        static let customAlreadyDecisionsURL = "https://gateway.example.com/custom/decisions"
        static let emptyProvider = "   "

        static let googlePrefixedModelID = "models/gemini-decision-1"
        static let googleNormalizedModelID = "gemini-decision-1"
        static let openRouterModelID = "typesafe/jev-large"
        static let primaryModelTitle = "Gemini Decision Primary"
        static let secondaryModelTitle = "Jev Large Backup"
        static let googleAPIKey = "AIzaSy-Test-Google-Decisions-Key"
        static let openRouterAPIKey = "sk-or-v1-test-decisions-key"

        static let validKeyAlpha = "Valid_Key-01"
        static let validKeyMaxLen = String(repeating: "q", count: DecisionsAPITokens.maxQuestionKeyLength)
        static let invalidKeyTooLong = String(repeating: "q", count: DecisionsAPITokens.maxQuestionKeyLength + 1)
        static let invalidKeyWithSpace = "bad key"
        static let invalidKeyWithDot = "bad.key"
        static let emptyKey = ""

        static let sampleStateText = "Evaluate repository architecture choice."
        static let sampleImageMime = "image/png"
        static let sampleImageBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        static let sampleImageResolution = "low"

        static let noulKey = "is_safe"
        static let choiceKey = "cache_backend"
        static let scoreKey = "code_quality"
        static let optionMemory = "memory"
        static let optionDisk = "disk"
        static let legendLow = "low"
        static let legendMedium = "medium"
        static let legendHigh = "high"

        static let safetyBlockedMessage = "Request blocked by safety filter"
        static let invalidArgumentStatus = "INVALID_ARGUMENT"
        static let unauthorizedMessage = "Invalid API key provided"
        static let rateLimitMessage = "Quota exceeded for decisions endpoint"
        static let retryAfterSeconds = "25"
        static let expectedRetryAfterSuffix = "(Retry-After: 25s)"
        static let serviceUnavailableMessage = "Upstream System One cluster overloaded"
    }

    // MARK: - 1. Резолвинг эндпоинтов и диалектов (Google Gemini vs OpenRouter vs Custom HTTPS)

    @Test("AC-1: LLMProviderEndpointResolver routes Google/Gemini to /v1beta/decisions, OpenRouter to /api/alpha/decisions, and custom HTTPS gateways accurately")
    func resolvesDecisionsEndpointsAndDialects() throws {
        for googleAlias in [Tokens.googleProvider, Tokens.geminiProvider, Tokens.googleGeminiProvider] {
            let resolved = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: googleAlias)
            #expect(resolved.endpointURL.absoluteString == DecisionsAPITokens.googleDecisionsEndpoint)
            #expect(resolved.dialect == .googleGemini)
        }

        let openRouterResolved = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: Tokens.openRouterProvider)
        #expect(openRouterResolved.endpointURL.absoluteString == DecisionsAPITokens.openRouterDecisionsEndpoint)
        #expect(openRouterResolved.dialect == .openRouterSystemOne)

        let customGoogle = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: Tokens.customGoogleBaseURL)
        #expect(customGoogle.endpointURL.absoluteString == DecisionsAPITokens.googleDecisionsEndpoint)
        #expect(customGoogle.dialect == .googleGemini)

        let customGateway = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: Tokens.customGatewayV1URL)
        #expect(customGateway.endpointURL.absoluteString == Tokens.customGatewayExpectedURL)
        #expect(customGateway.dialect == .openRouterSystemOne)

        let explicitDecisions = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: Tokens.customAlreadyDecisionsURL)
        #expect(explicitDecisions.endpointURL.absoluteString == Tokens.customAlreadyDecisionsURL)
        #expect(explicitDecisions.dialect == .openRouterSystemOne)

        #expect(throws: LLMRuntimeError.self) {
            _ = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: Tokens.emptyProvider)
        }
    }

    // MARK: - 2. Валидация ключей вопросов и сериализация тела для обоих диалектов + мультимодальные блоки

    @Test("AC-1: DecisionsWireCodec validates [A-Za-z0-9_-]{1,64} keys, encodes Google 'input' (stripping models/) vs OpenRouter 'state', and supports multimodal blocks")
    func validatesKeysAndEncodesDialectSpecificBodies() throws {
        #expect(DecisionsWireCodec.isValidQuestionKey(Tokens.validKeyAlpha))
        #expect(DecisionsWireCodec.isValidQuestionKey(Tokens.validKeyMaxLen))
        #expect(!DecisionsWireCodec.isValidQuestionKey(Tokens.emptyKey))
        #expect(!DecisionsWireCodec.isValidQuestionKey(Tokens.invalidKeyWithSpace))
        #expect(!DecisionsWireCodec.isValidQuestionKey(Tokens.invalidKeyWithDot))
        #expect(!DecisionsWireCodec.isValidQuestionKey(Tokens.invalidKeyTooLong))

        #expect(throws: LLMRuntimeError.self) {
            try DecisionsWireCodec.validateQuestions([:])
        }
        #expect(throws: LLMRuntimeError.self) {
            try DecisionsWireCodec.validateQuestions([Tokens.invalidKeyWithDot: .noul(instructions: "Check")])
        }

        let googleModel = LLMModelDescriptor(
            title: Tokens.primaryModelTitle,
            provider: Tokens.googleProvider,
            modelIdentifier: Tokens.googlePrefixedModelID,
            recommendedTag: .decision
        )
        let questions: [String: LLMDecisionQuestionPayload] = [
            Tokens.noulKey: .noul(
                instructions: "Is the operation safe?",
                trueDescription: "No side effects",
                falseDescription: "Mutates external state"
            ),
            Tokens.choiceKey: .choice(
                instructions: "Pick cache backend",
                criteria: [
                    Tokens.optionMemory: "Fast RAM cache",
                    Tokens.optionDisk: "Persistent SSD cache"
                ]
            ),
            Tokens.scoreKey: .score(
                instructions: "Rate maintainability",
                criteria: [Tokens.legendLow, Tokens.legendMedium, Tokens.legendHigh]
            )
        ]

        // Диалект Google Gemini: строковый "input", снятый префикс "models/", вклеивание true/false якорей в instructions без лишних ключей
        let textRequest = LLMDecisionsRequest(
            model: googleModel,
            apiKey: Tokens.googleAPIKey,
            inputText: Tokens.sampleStateText,
            questions: questions
        )
        let googleData = try DecisionsWireCodec.encodeRequestBody(for: textRequest, dialect: .googleGemini)
        let googleJSON = try #require(JSONSerialization.jsonObject(with: googleData) as? [String: Any])
        #expect(googleJSON[DecisionsAPITokens.model] as? String == Tokens.googleNormalizedModelID)
        #expect(googleJSON[DecisionsAPITokens.input] as? String == Tokens.sampleStateText)
        #expect(googleJSON[DecisionsAPITokens.state] == nil)
        let googleQuestions = try #require(googleJSON[DecisionsAPITokens.questions] as? [String: [String: Any]])
        let googleNoulQuestion = try #require(googleQuestions[Tokens.noulKey])
        #expect(googleNoulQuestion[DecisionsAPITokens.trueDescription] == nil)
        #expect(googleNoulQuestion[DecisionsAPITokens.falseDescription] == nil)
        let mergedNoulInstructions = try #require(googleNoulQuestion[DecisionsAPITokens.instructions] as? String)
        #expect(mergedNoulInstructions.contains("No side effects"))
        #expect(mergedNoulInstructions.contains("Mutates external state"))

        // Диалект OpenRouter System One: мультимодальный массив "state", сохранённый namespace "typesafe/jev-large" и явные true/false_description
        let openRouterModel = LLMModelDescriptor(
            title: Tokens.secondaryModelTitle,
            provider: Tokens.openRouterProvider,
            modelIdentifier: Tokens.openRouterModelID,
            recommendedTag: .decision
        )
        let multimodalRequest = LLMDecisionsRequest(
            model: openRouterModel,
            apiKey: Tokens.openRouterAPIKey,
            inputBlocks: [
                .text(Tokens.sampleStateText),
                .image(
                    mimeType: Tokens.sampleImageMime,
                    base64Data: Tokens.sampleImageBase64,
                    resolution: Tokens.sampleImageResolution
                )
            ],
            questions: questions
        )
        let openRouterData = try DecisionsWireCodec.encodeRequestBody(for: multimodalRequest, dialect: .openRouterSystemOne)
        let openRouterJSON = try #require(JSONSerialization.jsonObject(with: openRouterData) as? [String: Any])
        #expect(openRouterJSON[DecisionsAPITokens.model] as? String == Tokens.openRouterModelID)
        #expect(openRouterJSON[DecisionsAPITokens.input] == nil)
        let openRouterQuestions = try #require(openRouterJSON[DecisionsAPITokens.questions] as? [String: [String: Any]])
        #expect(openRouterQuestions[Tokens.noulKey]?[DecisionsAPITokens.trueDescription] as? String == "No side effects")
        #expect(openRouterQuestions[Tokens.noulKey]?[DecisionsAPITokens.falseDescription] as? String == "Mutates external state")
        let stateBlocks = try #require(openRouterJSON[DecisionsAPITokens.state] as? [[String: Any]])
        #expect(stateBlocks.count == 2)
        #expect(stateBlocks[0][DecisionsAPITokens.type] as? String == DecisionsAPITokens.text)
        #expect(stateBlocks[1][DecisionsAPITokens.type] as? String == DecisionsAPITokens.image)
        #expect(stateBlocks[1][DecisionsAPITokens.mimeType] as? String == Tokens.sampleImageMime)
        #expect(stateBlocks[1][DecisionsAPITokens.mediaResolution] as? String == Tokens.sampleImageResolution)
    }

    // MARK: - 3. Декодирование примитивов noul, choice, score (массив и словарь legend) и инвариант outputTokens == 0

    @Test("AC-1: DecisionsWireCodec decodes noul, choice, score (array & dictionary legend) and enforces usage.outputTokens == 0 across usage variants")
    func decodesAllPrimitivesAndZeroOutputUsageVariants() throws {
        let arrayLegendPayload = """
        {
          "answers": {
            "is_safe": { "type": "noul", "probability": 0.88, "confidence": 0.94 },
            "cache_backend": { "type": "choice", "selected": "memory", "probabilities": { "memory": 0.82, "disk": 0.18 }, "confidence": 0.86 },
            "code_quality": { "type": "score", "expected_score": 1.75, "probabilities": { "0": 0.05, "1": 0.15, "2": 0.80 }, "legend": ["low", "medium", "high"], "confidence": 0.91 }
          },
          "usage": { "total_input_tokens": 340, "cache_read_input_tokens": 120 }
        }
        """
        let decoded1 = try DecisionsWireCodec.decodeResponse(from: Data(arrayLegendPayload.utf8))
        #expect(decoded1.usage.inputTokens == 340)
        #expect(decoded1.usage.cacheReadInputTokens == 120)
        #expect(decoded1.usage.outputTokens == 0)
        #expect(decoded1.answers[Tokens.noulKey] == .noul(probability: 0.88, confidence: 0.94))
        #expect(decoded1.answers[Tokens.choiceKey] == .choice(selected: Tokens.optionMemory, probabilities: [Tokens.optionMemory: 0.82, Tokens.optionDisk: 0.18], confidence: 0.86))
        #expect(decoded1.answers[Tokens.scoreKey] == .score(expectedScore: 1.75, probabilities: ["0": 0.05, "1": 0.15, "2": 0.80], legend: [Tokens.legendLow, Tokens.legendMedium, Tokens.legendHigh], confidence: 0.91))

        // Декодирование словарного legend {"0": "low", "1": "high"} + prompt_tokens
        let dictLegendPayload = """
        {
          "answers": {
            "code_quality": { "expectedScore": 0.85, "probabilities": { "0": 0.15, "1": 0.85 }, "legend": { "1": "high", "0": "low" }, "confidence": 0.89 }
          },
          "usage": { "prompt_tokens": 210, "prompt_tokens_details": { "cached_tokens": 64 } }
        }
        """
        let decoded2 = try DecisionsWireCodec.decodeResponse(
            from: Data(dictLegendPayload.utf8),
            requestedQuestions: [Tokens.scoreKey: .score(instructions: "Score", criteria: [Tokens.legendLow, Tokens.legendHigh])]
        )
        #expect(decoded2.usage.inputTokens == 210)
        #expect(decoded2.usage.cacheReadInputTokens == 64)
        #expect(decoded2.usage.outputTokens == 0)
        #expect(decoded2.answers[Tokens.scoreKey] == .score(expectedScore: 0.85, probabilities: ["0": 0.15, "1": 0.85], legend: [Tokens.legendLow, Tokens.legendHigh], confidence: 0.89))

        // Декодирование Google usageMetadata.promptTokenCount + cachedContentTokenCount
        let googleUsagePayload = #"{"answers":{"is_safe":0.95},"usageMetadata":{"promptTokenCount":512,"cachedContentTokenCount":256}}"#
        let decoded3 = try DecisionsWireCodec.decodeResponse(from: Data(googleUsagePayload.utf8))
        #expect(decoded3.usage.inputTokens == 512)
        #expect(decoded3.usage.cacheReadInputTokens == 256)
        #expect(decoded3.usage.outputTokens == 0)
        #expect(decoded3.answers[Tokens.noulKey] == .noul(probability: 0.95, confidence: 1.0))

        // Реальный формат ответа Google v1beta/decisions (ключ "noul", "choice", "score", строковый confidence и вложенные объекты)
        let liveGooglePayload = """
        {
          "model": "gemini-decision-1",
          "answers": {
            "is_safe": { "type": "noul", "noul": 0.98, "confidence": "high" },
            "can_resolve_without_user": { "noul": 0.30, "confidence": "medium" },
            "cache_backend": { "type": "choice", "choice": "disk", "probabilities": { "memory": 0.12, "disk": 0.88 }, "confidence": "very_high" },
            "code_quality": { "type": "score", "score": 1.65, "probabilities": { "0": 0.05, "1": 0.25, "2": 0.70 }, "legend": ["low", "medium", "high"], "confidence": "low" }
          },
          "usage": { "input_tokens": 3912, "output_tokens": 999 }
        }
        """
        let decodedLive = try DecisionsWireCodec.decodeResponse(from: Data(liveGooglePayload.utf8))
        #expect(decodedLive.usage.inputTokens == 3912)
        #expect(decodedLive.usage.outputTokens == 0)
        #expect(decodedLive.answers[Tokens.noulKey] == .noul(probability: 0.98, confidence: 0.90))
        #expect(decodedLive.answers[DecisionsAPITokens.systemCanResolveQuestionKey] == .noul(probability: 0.30, confidence: 0.70))
        #expect(decodedLive.answers[Tokens.choiceKey] == .choice(selected: Tokens.optionDisk, probabilities: [Tokens.optionMemory: 0.12, Tokens.optionDisk: 0.88], confidence: 0.95))
        #expect(decodedLive.answers[Tokens.scoreKey] == .score(expectedScore: 1.65, probabilities: ["0": 0.05, "1": 0.25, "2": 0.70], legend: [Tokens.legendLow, Tokens.legendMedium, Tokens.legendHigh], confidence: 0.40))
    }

    // MARK: - 4. Заголовки URLSessionLLMDecisionsClient и HTTP-маппинг LLMHTTPErrorMapper (400, 401, 429, 503)

    @Test("AC-1: URLSessionLLMDecisionsClient sets dialect headers accurately and LLMHTTPErrorMapper maps 400 safety, 401, 429 Retry-After, and 503")
    func buildsDialectURLRequestsAndMapsHTTPErrors() throws {
        let questions: [String: LLMDecisionQuestionPayload] = [Tokens.noulKey: .noul(instructions: "Check invariant")]
        let googleModel = LLMModelDescriptor(title: Tokens.primaryModelTitle, provider: Tokens.googleProvider, modelIdentifier: Tokens.googleNormalizedModelID, recommendedTag: .decision)
        let googleResolved = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: googleModel.provider)
        let googleURLReq = try URLSessionLLMDecisionsClient.buildURLRequest(
            for: LLMDecisionsRequest(model: googleModel, apiKey: Tokens.googleAPIKey, inputText: Tokens.sampleStateText, questions: questions),
            apiKey: Tokens.googleAPIKey,
            resolved: googleResolved
        )
        #expect(googleURLReq.httpMethod == LLMHTTPWireTokens.httpPostMethod)
        #expect(googleURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.googleAPIKeyHeader) == Tokens.googleAPIKey)
        #expect(googleURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.authorizationHeader) == nil)

        let openRouterModel = LLMModelDescriptor(title: Tokens.secondaryModelTitle, provider: Tokens.openRouterProvider, modelIdentifier: Tokens.openRouterModelID, recommendedTag: .decision)
        let openRouterResolved = try LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider: openRouterModel.provider)
        let openRouterURLReq = try URLSessionLLMDecisionsClient.buildURLRequest(
            for: LLMDecisionsRequest(model: openRouterModel, apiKey: Tokens.openRouterAPIKey, inputText: Tokens.sampleStateText, questions: questions),
            apiKey: Tokens.openRouterAPIKey,
            resolved: openRouterResolved
        )
        #expect(openRouterURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.authorizationHeader) == "\(LLMHTTPWireTokens.bearerPrefix)\(Tokens.openRouterAPIKey)")
        #expect(openRouterURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.refererHeader) == LLMHTTPWireTokens.openRouterRefererValue)
        #expect(openRouterURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.titleHeader) == LLMHTTPWireTokens.openRouterTitleValue)
        #expect(openRouterURLReq.value(forHTTPHeaderField: LLMHTTPWireTokens.googleAPIKeyHeader) == nil)

        let endpointURL = googleResolved.endpointURL
        let makeHTTPResponse: (Int, [String: String]) throws -> HTTPURLResponse = { code, headers in
            try #require(HTTPURLResponse(url: endpointURL, statusCode: code, httpVersion: nil, headerFields: headers))
        }

        // HTTP 400 Safety JSON
        let safetyBody = Data(#"{"error":{"message":"\#(Tokens.safetyBlockedMessage)","status":"\#(Tokens.invalidArgumentStatus)"}}"#.utf8)
        let err400 = LLMHTTPErrorMapper.mapHTTPError(
            httpResponse: try makeHTTPResponse(400, [:]),
            bodyData: safetyBody,
            modelTitle: Tokens.primaryModelTitle
        )
        if case let .networkFailure(msg) = err400 {
            #expect(msg.contains(Tokens.safetyBlockedMessage))
            #expect(msg.contains(Tokens.invalidArgumentStatus))
        } else {
            Issue.record("Expected .networkFailure for HTTP 400, got \(err400)")
        }

        // HTTP 401 Authentication
        let err401 = LLMHTTPErrorMapper.mapHTTPError(
            httpResponse: try makeHTTPResponse(401, [:]),
            bodyData: Data(#"{"error":{"message":"\#(Tokens.unauthorizedMessage)"}}"#.utf8),
            modelTitle: Tokens.primaryModelTitle
        )
        if case let .authenticationFailed(title, msg) = err401 {
            #expect(title == Tokens.primaryModelTitle)
            #expect(msg.contains(Tokens.unauthorizedMessage))
        } else {
            Issue.record("Expected .authenticationFailed for HTTP 401, got \(err401)")
        }

        // HTTP 429 Rate Limit + Retry-After
        let err429 = LLMHTTPErrorMapper.mapHTTPError(
            httpResponse: try makeHTTPResponse(429, [LLMHTTPWireTokens.retryAfterHeader: Tokens.retryAfterSeconds]),
            bodyData: Data(#"{"error":{"message":"\#(Tokens.rateLimitMessage)"}}"#.utf8),
            modelTitle: Tokens.primaryModelTitle
        )
        if case let .rateLimitedOrQuotaExhausted(code, msg) = err429 {
            #expect(code == 429)
            #expect(msg.contains(Tokens.rateLimitMessage))
            #expect(msg.contains(Tokens.expectedRetryAfterSuffix))
        } else {
            Issue.record("Expected .rateLimitedOrQuotaExhausted for HTTP 429, got \(err429)")
        }

        // HTTP 503 Server Error
        let err503 = LLMHTTPErrorMapper.mapHTTPError(
            httpResponse: try makeHTTPResponse(503, [:]),
            bodyData: Data(#"{"error":{"message":"\#(Tokens.serviceUnavailableMessage)"}}"#.utf8),
            modelTitle: Tokens.primaryModelTitle
        )
        if case let .serverError(code, msg) = err503 {
            #expect(code == 503)
            #expect(msg.contains(Tokens.serviceUnavailableMessage))
        } else {
            Issue.record("Expected .serverError for HTTP 503, got \(err503)")
        }
    }

    // MARK: - 5. DecisionsChainExecutor: failover без API-ключа, ротация при 429, таймаут и телеметрия 0 outputTokens

    @Test("AC-1 & AC-8: DecisionsChainExecutor fails over on missing API key, rotates chain on 429 cooldown, enforces timeoutMilliseconds, and reports outputTokens == 0")
    func executesChainFailoverCooldownTimeoutAndTelemetry() async throws {
        let primaryModel = LLMModelDescriptor(title: Tokens.primaryModelTitle, provider: Tokens.googleProvider, modelIdentifier: Tokens.googleNormalizedModelID, recommendedTag: .decision)
        let secondaryModel = LLMModelDescriptor(title: Tokens.secondaryModelTitle, provider: Tokens.openRouterProvider, modelIdentifier: Tokens.openRouterModelID, recommendedTag: .decision)

        // 5.1. Отсутствие API-ключа у первой модели переключает на вторую и фиксирует didFallback + outputTokens == 0
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Tokens.openRouterAPIKey, forModelID: secondaryModel.id)

        let mockClient = MockDecisionsTransportClient()
        mockClient.enqueue { _ in
            LLMDecisionsResponse(answers: [Tokens.noulKey: .noul(probability: 0.91, confidence: 0.95)], usage: LLMTokenUsage(inputTokens: 150, outputTokens: 99))
        }

        let rateCoordinator = LLMRateLimitThrottleCoordinator(minimumPacingMilliseconds: 0)
        let executor = DecisionsChainExecutor(
            keychainStore: keychain, decisionsClient: mockClient, rateLimitCoordinator: rateCoordinator, rateLimitMode: .rateLimited, sleepProvider: { _ in }
        )
        let telemetryReports = Mutex<[CognitiveStepTelemetryReport]>([])
        let questions: [String: LLMDecisionQuestionPayload] = [Tokens.noulKey: .noul(instructions: "Verify safety")]

        let failoverOutcome = await executor.evaluateWithFallback(
            actorTag: .mainAgent, moduleKind: .decision, chain: [primaryModel, secondaryModel],
            inputText: Tokens.sampleStateText, questions: questions,
            onStepTelemetryEmitted: { report in telemetryReports.withLock { $0.append(report) } }
        )
        guard case let .success(response, usedModel, _) = failoverOutcome else {
            Issue.record("Expected failover to secondary model to succeed")
            return
        }
        #expect(usedModel.id == secondaryModel.id)
        #expect(response.usage.outputTokens == 0)
        let reports = telemetryReports.withLock { $0 }
        #expect(reports.count == 1)
        #expect(reports[0].moduleKind == .decision)
        #expect(reports[0].usage.inputTokens == 150)
        #expect(reports[0].usage.outputTokens == 0)
        #expect(reports[0].declaredToolCount == 0)
        #expect(reports[0].toolCallsEmittedCount == 0)
        #expect(reports[0].cacheAnalytics.cacheBustReason == .modelFallback)

        // 5.2. HTTP 429 на первой модели переводит её в cooldown и ротирует цепочку при следующем вызове
        try keychain.saveAPIKey(Tokens.googleAPIKey, forModelID: primaryModel.id)
        mockClient.enqueue { _ in
            throw LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: Tokens.rateLimitMessage)
        }
        mockClient.enqueue { _ in
            LLMDecisionsResponse(
                answers: [Tokens.noulKey: .noul(probability: 0.80, confidence: 0.85)],
                usage: LLMTokenUsage(inputTokens: 90, outputTokens: 0)
            )
        }
        mockClient.enqueue { _ in
            LLMDecisionsResponse(
                answers: [Tokens.noulKey: .noul(probability: 0.84, confidence: 0.88)],
                usage: LLMTokenUsage(inputTokens: 95, outputTokens: 0)
            )
        }

        _ = await executor.evaluateWithFallback(
            chain: [primaryModel, secondaryModel],
            inputText: Tokens.sampleStateText,
            questions: questions
        )
        let rotatedOutcome = await executor.evaluateWithFallback(
            chain: [primaryModel, secondaryModel],
            inputText: Tokens.sampleStateText,
            questions: questions
        )
        guard case let .success(_, rotatedModel, _) = rotatedOutcome else {
            Issue.record("Expected rotated chain call to succeed immediately on secondary model")
            return
        }
        #expect(rotatedModel.id == secondaryModel.id)
        #expect(mockClient.recordedRequests.last?.model.id == secondaryModel.id)

        // 5.3. Гонка по таймауту (timeoutMilliseconds)
        mockClient.enqueue { _ in
            try await Task.sleep(for: .milliseconds(500))
            return LLMDecisionsResponse(answers: [:], usage: .zero)
        }
        let timeoutOutcome = await executor.evaluateWithFallback(
            chain: [secondaryModel],
            inputText: Tokens.sampleStateText,
            questions: questions,
            timeoutMilliseconds: 35
        )
        if case let .failure(errorMessage) = timeoutOutcome {
            #expect(errorMessage.contains(DecisionsAPITokens.timeoutErrorMarker))
        } else {
            Issue.record("Expected timeout failure when request exceeds timeoutMilliseconds")
        }
    }
}

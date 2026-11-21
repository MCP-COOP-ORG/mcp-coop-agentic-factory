// ABOUTME: EngineRuntimeTests/LLMRateLimitHeaderExtractorTests.swift
// ROLE: Юнит-тесты извлечения HTTP rate-limit заголовков провайдеров и обратной совместимости декодирования JSONL шагов.
// BOUNDARIES: Изолированные юнит-тесты без сетевых запросов и дискового ввода-вывода.
// CONTEXT: Проверяет OpenAI/Anthropic заголовки, Retry-After при 429, частичные заголовки и nil при их отсутствии.

@testable import Domain
@testable import EngineRuntime
import Foundation
import Testing

@Suite("LLM Rate-Limit Header Extractor & Step Backward Compatibility")
struct LLMRateLimitHeaderExtractorTests {
    @Test("Extracts OpenAI/OpenRouter rate-limit headers from HTTPURLResponse")
    func extractsOpenAIHeaders() throws {
        let url = try #require(URL(string: "https://api.openai.com/v1/chat/completions"))
        let response = try #require(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: [
                "x-ratelimit-limit-requests": "60",
                "x-ratelimit-remaining-requests": "45",
                "x-ratelimit-reset-requests": "12s",
                "x-ratelimit-limit-tokens": "100000",
                "x-ratelimit-remaining-tokens": "80000",
                "x-ratelimit-reset-tokens": "1m"
            ]
        ))

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = try #require(LLMHTTPErrorMapper.extractRateLimitSnapshot(
            from: response,
            modelKey: "openai::gpt-4o",
            now: now
        ))

        #expect(snapshot.source == .providerHTTPHeaders)
        #expect(snapshot.requestsLimit == 60)
        #expect(snapshot.requestsRemaining == 45)
        #expect(snapshot.requestsResetAt == now.addingTimeInterval(12))
        #expect(snapshot.tokensLimit == 100_000)
        #expect(snapshot.tokensRemaining == 80_000)
        #expect(snapshot.tokensResetAt == now.addingTimeInterval(60))
        #expect(snapshot.isRateLimited429 == false)
        #expect(snapshot.cooldownUntil == nil)
    }

    @Test("Extracts Anthropic headers and 429 Retry-After cooldown")
    func extractsAnthropic429Headers() throws {
        let url = try #require(URL(string: "https://api.anthropic.com/v1/messages"))
        let response = try #require(HTTPURLResponse(
            url: url,
            statusCode: 429,
            httpVersion: nil,
            headerFields: [
                "anthropic-ratelimit-requests-limit": "50",
                "anthropic-ratelimit-requests-remaining": "0",
                "Retry-After": "25"
            ]
        ))

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = try #require(LLMHTTPErrorMapper.extractRateLimitSnapshot(
            from: response,
            modelKey: "anthropic::claude-sonnet-4",
            now: now
        ))

        #expect(snapshot.isRateLimited429 == true)
        #expect(snapshot.requestsLimit == 50)
        #expect(snapshot.requestsRemaining == 0)
        #expect(snapshot.cooldownRemainingSeconds(at: now) == 25)
        #expect(snapshot.cooldownRemainingSeconds(at: now.addingTimeInterval(30)) == nil)
    }

    @Test("Handles partial TPM-only headers, invalid Retry-After, and returns nil when no quota headers exist")
    func handlesPartialAndMissingHeaders() throws {
        let url = try #require(URL(string: "https://api.openai.com/v1/chat/completions"))

        let tpmOnly = try #require(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: [
                "x-ratelimit-limit-tokens": "50000",
                "x-ratelimit-remaining-tokens": "25000"
            ]
        ))
        let tpmSnap = try #require(LLMHTTPErrorMapper.extractRateLimitSnapshot(from: tpmOnly, modelKey: "openai::gpt-4o"))
        #expect(tpmSnap.requestsLimit == nil)
        #expect(tpmSnap.tokensLimit == 50_000)

        let invalidRetryAfter = try #require(HTTPURLResponse(
            url: url,
            statusCode: 429,
            httpVersion: nil,
            headerFields: ["Retry-After": "not-a-number"]
        ))
        let snap429 = try #require(LLMHTTPErrorMapper.extractRateLimitSnapshot(from: invalidRetryAfter, modelKey: "openai::gpt-4o"))
        #expect(snap429.isRateLimited429 == true)
        #expect(snap429.cooldownUntil == nil)

        let plainOK = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [:]))
        #expect(LLMHTTPErrorMapper.extractRateLimitSnapshot(from: plainOK, modelKey: "openai::gpt-4o") == nil)
    }

    @Test("Decodes legacy AgentTelemetryStepRecord JSON without new optional fields")
    func decodesLegacyStepJSON() throws {
        let legacyJSON = """
        {
          "schema_version": "1.0",
          "id": "11111111-1111-4111-8111-111111111111",
          "timestamp": "2026-01-01T00:00:00Z",
          "project_name": "legacy-proj",
          "session_id": "22222222-2222-4222-8222-222222222222",
          "turn_id": "33333333-3333-4333-8333-333333333333",
          "turn_index": 1,
          "prompt_preview": "Hello",
          "step_index": 1,
          "agent_actor": {"mainAgent": {}},
          "engineering_mode": "loop",
          "module_kind": "THK",
          "provider_kind": "OpenAI",
          "model_id": "gpt-4o",
          "model_display_name": "GPT-4o",
          "usage": {
            "input_tokens": 100,
            "output_tokens": 50,
            "cache_read_input_tokens": 0,
            "cache_creation_input_tokens": 0,
            "reasoning_output_tokens": 0
          },
          "system_prompt_tokens": 20,
          "declared_tool_count": 2,
          "tool_calls_emitted_count": 0,
          "ttft_ms": 120,
          "duration_ms": 500,
          "finish_status": "completed"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try #require(legacyJSON.data(using: .utf8))
        let record = try decoder.decode(AgentTelemetryStepRecord.self, from: data)

        #expect(record.toolExecutionDurationMilliseconds == nil)
        #expect(record.toolFailuresCount == nil)
        #expect(record.wasFailoverAttempt == nil)
    }
}

// ABOUTME: EngineRuntimeTests/LLMToolAndDecisionsWireCodecsTests.swift
// ROLE: Модульные тесты сериализации/парсинга кодеков OpenAI, Anthropic, Decisions API, кэш-политик и HTTP-ошибок LLM.
// BOUNDARIES: Запрещены реальные сетевые запросы и обращения к внешним API; тестируются детерминированные байтовые контракты.
// CONTEXT: spec/phase-2-headless-engine-sdd.md (Slice 2.5 — LLM Wire Codecs & Error Mapping)

import CommonFoundation
import Domain
import Foundation
import Testing
@testable import EngineRuntime

@Suite("LLM Wire Codecs, Prompt Cache Policy & HTTP Error Mapper")
struct LLMToolAndDecisionsWireCodecsTests {
    private static let sampleToolZ = AgentToolDefinition(
        name: "z_search",
        description: "Search symbols",
        properties: [
            AgentToolParameterProperty(
                name: "query",
                type: AgentToolTokens.stringSchemaType,
                description: "Search pattern"
            )
        ],
        requiredParameters: ["query"]
    )

    private static let sampleToolA = AgentToolDefinition(
        name: "a_read_file",
        description: "Read file lines",
        properties: [
            AgentToolParameterProperty(
                name: "path",
                type: AgentToolTokens.stringSchemaType,
                description: "Relative file path"
            )
        ],
        requiredParameters: ["path"]
    )

    @Test("Prompt cache wire policy produces deterministic SHA-256 keys and canonical tool signatures")
    func promptCachePolicyDeterminism() {
        let sessionID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let keyMainThk = LLMPromptCacheWirePolicy.makePromptCacheKey(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking
        )
        let keyMainExc = LLMPromptCacheWirePolicy.makePromptCacheKey(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .execution
        )
        #expect(keyMainThk.count == SHA256DigestTokens.fullDigestLength)
        #expect(keyMainThk != keyMainExc)

        let sigReversed = LLMPromptCacheWirePolicy.makeToolsSignatureHash([Self.sampleToolZ, Self.sampleToolA])
        let sigOrdered = LLMPromptCacheWirePolicy.makeToolsSignatureHash([Self.sampleToolA, Self.sampleToolZ])
        #expect(sigReversed == sigOrdered)

        let openAIModel = LLMModelDescriptor(
            title: "GPT-5",
            provider: "OpenAI",
            modelIdentifier: "gpt-5"
        )
        let hints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            systemPrompt: "System invariant",
            tools: [Self.sampleToolZ, Self.sampleToolA]
        )
        #expect(LLMPromptCacheWirePolicy.shouldInjectOpenAIPromptCacheKey(for: openAIModel, cacheHints: hints))

        let openRouterClaude = LLMModelDescriptor(
            title: "Claude via OR",
            provider: "OpenRouter",
            modelIdentifier: "anthropic/claude-sonnet-4"
        )
        let openRouterDeepSeek = LLMModelDescriptor(
            title: "DeepSeek via OR",
            provider: "OpenRouter",
            modelIdentifier: "deepseek/deepseek-chat"
        )
        #expect(LLMPromptCacheWirePolicy.shouldInjectOpenRouterCacheControl(for: openRouterClaude))
        #expect(!LLMPromptCacheWirePolicy.shouldInjectOpenRouterCacheControl(for: openRouterDeepSeek))
    }

    @Test("OpenAI wire codec injects prompt_cache_key, sorts tools, and preserves Gemini thought_signature")
    func openAIRequestEncodingAndStreamAccumulation() throws {
        let geminiModel = LLMModelDescriptor(
            title: "Gemini Pro",
            provider: "OpenRouter",
            modelIdentifier: "google/gemini-2.5-pro"
        )
        let priorCall = AgentToolCall(
            id: "call_1",
            toolName: "a_read_file",
            argumentsJSON: "{\"path\":\"Package.swift\"}",
            thoughtSignature: nil
        )
        let request = LLMChatRequest(
            model: geminiModel,
            apiKey: "sk-test",
            messages: [
                LLMChatMessage(role: .user, content: "Inspect Package.swift"),
                LLMChatMessage(role: .agent, content: "", toolCalls: [priorCall]),
                LLMChatMessage(
                    role: .user,
                    content: "swift-tools-version: 6.2",
                    toolCallID: "call_1",
                    toolName: "a_read_file"
                ),
                LLMChatMessage(role: .user, content: "Summarize")
            ],
            systemPrompt: "Follow strict Swift 6 rules.",
            tools: [Self.sampleToolZ, Self.sampleToolA],
            cacheHints: LLMPromptCacheHints(promptCacheKey: "key-abc", isExplicitBreakpointEnabled: true)
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let encodedTools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        let firstFn = try #require(encodedTools.first?["function"] as? [String: Any])
        #expect(firstFn[AgentToolTokens.wireNameKey] as? String == "a_read_file")

        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let assistantMsg = messages[2]
        let toolCalls = try #require(assistantMsg["tool_calls"] as? [[String: Any]])
        let extra = try #require(toolCalls.first?[AgentToolTokens.wireExtraContentKey] as? [String: Any])
        let googleVendor = try #require(extra[AgentToolTokens.wireGoogleVendorKey] as? [String: Any])
        #expect(
            googleVendor[AgentToolTokens.wireThoughtSignatureSnakeKey] as? String
                == AgentToolTokens.geminiSkipThoughtSignatureSentinel
        )

        let lastMsgBlocks = try #require(messages.last?[AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(lastMsgBlocks.last?[AgentCacheTokens.cacheControlKey] != nil)

        var accumulator = OpenAIToolWireCodec.StreamAccumulator()
        let chunk1: [String: Any] = [
            "choices": [
                [
                    "delta": [
                        "content": "Checking ",
                        "tool_calls": [
                            [
                                "index": 0,
                                "id": "call_99",
                                "function": ["name": "a_read", "arguments": "{\"pa"],
                                "extra_content": ["google": ["thought_signature": "sig-xyz"]]
                            ]
                        ]
                    ]
                ]
            ]
        ]
        let chunk2: [String: Any] = [
            "choices": [
                [
                    "delta": [
                        "tool_calls": [
                            [
                                "index": 0,
                                "function": ["name": "_file", "arguments": "th\":\"README.md\"}"]
                            ]
                        ]
                    ]
                ]
            ],
            "usage": [
                "prompt_tokens": 120,
                "completion_tokens": 30,
                "prompt_tokens_details": ["cached_tokens": 80],
                "completion_tokens_details": ["reasoning_tokens": 10]
            ]
        ]

        let events1 = accumulator.consume(json: chunk1)
        #expect(events1 == [.textDelta("Checking ")])

        let events2 = accumulator.consume(json: chunk2)
        #expect(
            events2 == [
                .usage(
                    LLMTokenUsage(
                        inputTokens: 120,
                        outputTokens: 30,
                        cacheReadInputTokens: 80,
                        cacheCreationInputTokens: 0,
                        reasoningOutputTokens: 10
                    )
                )
            ]
        )

        let flushed = accumulator.flushFinishedToolCalls()
        #expect(
            flushed == [
                .toolCall(
                    AgentToolCall(
                        id: "call_99",
                        toolName: "a_read_file",
                        argumentsJSON: "{\"path\":\"README.md\"}",
                        thoughtSignature: "sig-xyz"
                    )
                )
            ]
        )
    }

    @Test("Anthropic wire codec injects 3-contour cache_control breakpoints and accumulates input_json_delta")
    func anthropicRequestEncodingAndStreamAccumulation() throws {
        let claudeModel = LLMModelDescriptor(
            title: "Claude Sonnet",
            provider: "Anthropic",
            modelIdentifier: "claude-sonnet-4-20250514"
        )
        let request = LLMChatRequest(
            model: claudeModel,
            apiKey: "sk-ant-test",
            messages: [
                LLMChatMessage(role: .user, content: "Run tests")
            ],
            systemPrompt: "System prompt",
            tools: [Self.sampleToolZ, Self.sampleToolA],
            cacheHints: LLMPromptCacheHints(promptCacheKey: "ant-key", isExplicitBreakpointEnabled: true)
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: 4096)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let systemBlocks = try #require(json["system"] as? [[String: Any]])
        #expect(systemBlocks.first?[AgentCacheTokens.cacheControlKey] != nil)

        let toolsPayload = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        #expect(toolsPayload.count == 2)
        #expect(toolsPayload[0][AgentCacheTokens.cacheControlKey] == nil)
        #expect(toolsPayload[1][AgentCacheTokens.cacheControlKey] != nil)

        var accumulator = AnthropicToolWireCodec.StreamAccumulator()
        _ = accumulator.consume(json: [
            "type": "message_start",
            "message": [
                "usage": [
                    "input_tokens": 50,
                    "cache_read_input_tokens": 200,
                    "cache_creation_input_tokens": 25
                ]
            ]
        ])
        _ = accumulator.consume(json: [
            "type": "content_block_start",
            "index": 1,
            "content_block": ["type": "tool_use", "id": "toolu_7", "name": "a_read_file"]
        ])
        _ = accumulator.consume(json: [
            "type": "content_block_delta",
            "index": 1,
            "delta": ["type": "input_json_delta", "partial_json": "{\"path\":\"Main.swift\"}"]
        ])
        let stopBlockEvents = accumulator.consume(json: ["type": "content_block_stop", "index": 1])
        #expect(
            stopBlockEvents == [
                .toolCall(AgentToolCall(id: "toolu_7", toolName: "a_read_file", argumentsJSON: "{\"path\":\"Main.swift\"}"))
            ]
        )

        _ = accumulator.consume(json: [
            "type": "message_delta",
            "usage": ["output_tokens": 42]
        ])
        let stopMessageEvents = accumulator.consume(json: ["type": "message_stop"])
        #expect(
            stopMessageEvents == [
                .usage(
                    LLMTokenUsage(
                        inputTokens: 275,
                        outputTokens: 42,
                        cacheReadInputTokens: 200,
                        cacheCreationInputTokens: 25,
                        reasoningOutputTokens: 0
                    )
                )
            ]
        )
    }

    @Test("Decisions wire request and response codecs handle both dialects and enforce 0 output tokens")
    func decisionsWireRequestAndResponseCodecs() throws {
        #expect(DecisionsWireCodec.isValidQuestionKey("safety_verdict-1"))
        #expect(!DecisionsWireCodec.isValidQuestionKey(""))
        #expect(!DecisionsWireCodec.isValidQuestionKey("invalid space"))

        let geminiDecModel = LLMModelDescriptor(
            title: "Gemini Decision",
            provider: "Google Gemini",
            modelIdentifier: "models/gemini-decision-1",
            recommendedTag: .decision
        )
        let questions: [String: LLMDecisionQuestionPayload] = [
            "can_resolve": .noul(
                instructions: "Is this clear?",
                trueDescription: "All constraints specified",
                falseDescription: "Ambiguous scope"
            ),
            "pick_mode": .choice(
                instructions: "Choose execution strategy",
                criteria: ["fast": "Quick check", "deep": "Full audit"]
            ),
            "quality": .score(
                instructions: "Rate readiness",
                criteria: ["poor", "ok", "great"]
            )
        ]
        let req = LLMDecisionsRequest(
            model: geminiDecModel,
            apiKey: "gem-key",
            inputText: "State snapshot",
            questions: questions
        )

        let geminiData = try DecisionsWireCodec.encodeRequestBody(for: req, dialect: .googleGemini)
        let geminiJSON = try #require(try JSONSerialization.jsonObject(with: geminiData) as? [String: Any])
        #expect(geminiJSON["model"] as? String == "gemini-decision-1")
        #expect(geminiJSON["input"] as? String == "State snapshot")
        let encodedQuestions = try #require(geminiJSON["questions"] as? [String: [String: Any]])
        let noulInstructions = try #require(encodedQuestions["can_resolve"]?["instructions"] as? String)
        #expect(noulInstructions.contains("True when: All constraints specified"))

        let openRouterData = try DecisionsWireCodec.encodeRequestBody(for: req, dialect: .openRouterSystemOne)
        let openRouterJSON = try #require(try JSONSerialization.jsonObject(with: openRouterData) as? [String: Any])
        #expect(openRouterJSON["state"] as? String == "State snapshot")

        let rawResponsePayload: [String: Any] = [
            "answers": [
                "can_resolve": ["probability": 0.92, "confidence": "very_high"],
                "pick_mode": ["probabilities": ["fast": 0.15, "deep": 0.85]],
                "quality": ["probabilities": ["0": 0.1, "1": 0.2, "2": 0.7]]
            ],
            "usageMetadata": [
                "promptTokenCount": 310,
                "cachedContentTokenCount": 200,
                "candidatesTokenCount": 999
            ]
        ]
        let rawResponseData = try JSONSerialization.data(withJSONObject: rawResponsePayload)
        let decoded = try DecisionsWireCodec.decodeResponse(
            from: rawResponseData,
            requestedQuestions: questions,
            modelTitle: geminiDecModel.title
        )

        #expect(decoded.usage.inputTokens == 310)
        #expect(decoded.usage.cacheReadInputTokens == 200)
        #expect(decoded.usage.outputTokens == 0)
        #expect(decoded.answers["can_resolve"] == .noul(probability: 0.92, confidence: 0.95))
        if case let .choice(selected, _, confidence) = decoded.answers["pick_mode"] {
            #expect(selected == "deep")
            #expect(confidence == 0.85)
        } else {
            Issue.record("Expected choice answer for pick_mode")
        }
        if case let .score(expectedScore, _, legend, _) = decoded.answers["quality"] {
            #expect(abs(expectedScore - 1.6) < 0.0001)
            #expect(legend == ["poor", "ok", "great"])
        } else {
            Issue.record("Expected score answer for quality")
        }
    }

    @Test("LLMHTTPErrorMapper and SSE line validator classify provider errors and Retry-After headers")
    func httpErrorMapperAndSSEValidation() throws {
        let url = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
        let rateLimitHTTP = try #require(
            HTTPURLResponse(
                url: url,
                statusCode: 429,
                httpVersion: "HTTP/1.1",
                headerFields: ["Retry-After": "18"]
            )
        )
        let errorJSON = "{\"error\":{\"message\":\"Rate limit exceeded\",\"code\":\"rate_limit\"}}"
        let mapped429 = LLMHTTPErrorMapper.mapHTTPError(
            httpResponse: rateLimitHTTP,
            bodyText: errorJSON,
            modelTitle: "Claude"
        )
        if case let .rateLimitedOrQuotaExhausted(statusCode, message) = mapped429 {
            #expect(statusCode == 429)
            #expect(message.contains("Rate limit exceeded"))
            #expect(message.contains("18s"))
        } else {
            Issue.record("Expected rateLimitedOrQuotaExhausted error")
        }

        let authErr = LLMHTTPErrorMapper.mapStatusCodeToError(401, modelTitle: "GPT-5", message: "Invalid key")
        #expect(authErr == .authenticationFailed(modelTitle: "GPT-5", message: "Invalid key"))
        #expect(authErr.shouldTriggerFallback)

        #expect(try URLSessionLLMStreamingClient.extractValidatedSSEJSON(": keepalive") == nil)
        #expect(try URLSessionLLMStreamingClient.extractValidatedSSEJSON("data: [DONE]") == nil)
        let parsedDelta = try URLSessionLLMStreamingClient.parseSSEDataLine(
            "data: {\"choices\":[{\"delta\":{\"content\":\"Hello\"}}]}",
            wireProtocol: .openAICompatible
        )
        #expect(parsedDelta == "Hello")
    }
}

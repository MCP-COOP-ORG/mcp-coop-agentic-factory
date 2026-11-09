//
//  LLMTokenUsageCodecTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для извлечения телеметрии токенов OpenAI/Anthropic и оценки весов токенов ContextGraphTokenEstimator (AC-1, AC-5 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("LLM Token Usage Codec & Context Weight Audit Tests (AC-1, AC-5)")
struct LLMTokenUsageCodecTests {
    private enum TestTokens {
        static let sampleModel = LLMModelDescriptor(
            title: "Claude 3.5 Sonnet",
            provider: "Anthropic",
            modelIdentifier: "claude-3-5-sonnet-20241022"
        )
        static let sampleOpenAIModel = LLMModelDescriptor(
            title: "GPT-4o",
            provider: "OpenAI",
            modelIdentifier: "gpt-4o"
        )
        static let testPrompt = "Hello world"
        static let sampleAPIKey = "sk-test-telemetry"
        static let rootNodeID = "graph:index"
        static let modNodeID = "module:core-runtime"
        static let conNodeID = "contract:core-runtime"
    }

    // MARK: - 1. OpenAI-Compatible Codec Tests (AC-5)

    @Test("AC-5: OpenAI encodeRequestBody includes stream_options.include_usage = true")
    func openAIRequestBodyIncludesStreamOptions() throws {
        let request = LLMChatRequest(
            model: TestTokens.sampleOpenAIModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.testPrompt)
            ]
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])

        #expect(json[AgentToolTokens.wireStreamKey] as? Bool == true)
        let streamOptions = try #require(json["stream_options"] as? [String: Any])
        #expect(streamOptions["include_usage"] as? Bool == true)
    }

    @Test("AC-5: OpenAI StreamAccumulator parses usage from final chunk with empty choices")
    func openAIParsesFinalUsageChunkWithEmptyChoices() throws {
        var accumulator = OpenAIToolWireCodec.StreamAccumulator()

        let usageChunk: [String: Any] = [
            "choices": [] as [[String: Any]],
            "usage": [
                "prompt_tokens": 1200,
                "completion_tokens": 350,
                "prompt_tokens_details": [
                    "cached_tokens": 900,
                    "cache_creation_input_tokens": 100
                ],
                "completion_tokens_details": [
                    "reasoning_tokens": 120
                ]
            ]
        ]

        let events = accumulator.consume(json: usageChunk)
        #expect(events.count == 1)

        guard case let .usage(usage)? = events.first else {
            Issue.record("Expected .usage event in final chunk")
            return
        }

        #expect(usage.inputTokens == 1200)
        #expect(usage.outputTokens == 350)
        #expect(usage.cacheReadInputTokens == 900)
        #expect(usage.cacheCreationInputTokens == 100)
        #expect(usage.reasoningOutputTokens == 120)
        #expect(usage.uncachedInputTokens == 200)
        #expect(usage.cacheHitPercentage == 75)
        #expect(usage.totalTokens == 1550)
    }

    @Test("AC-5: OpenAI StreamAccumulator parses DeepSeek top-level prompt_cache_hit_tokens")
    func openAIParsesDeepSeekCacheHitTokens() throws {
        var accumulator = OpenAIToolWireCodec.StreamAccumulator()

        let deepSeekChunk: [String: Any] = [
            "choices": [] as [[String: Any]],
            "usage": [
                "prompt_tokens": 1000,
                "completion_tokens": 200,
                "prompt_cache_hit_tokens": 800
            ]
        ]

        let events = accumulator.consume(json: deepSeekChunk)
        #expect(events.count == 1)

        guard case let .usage(usage)? = events.first else {
            Issue.record("Expected .usage event for DeepSeek chunk")
            return
        }

        #expect(usage.inputTokens == 1000)
        #expect(usage.outputTokens == 200)
        #expect(usage.cacheReadInputTokens == 800)
        #expect(usage.uncachedInputTokens == 200)
        #expect(usage.cacheHitPercentage == 80)
    }

    // MARK: - 2. Anthropic Messages Codec Tests (AC-5)

    @Test("AC-5: Anthropic StreamAccumulator accumulates message_start and delta and emits normalized usage on stop")
    func anthropicAccumulatesUsageAndEmitsOnStop() throws {
        var accumulator = AnthropicToolWireCodec.StreamAccumulator()

        let startChunk: [String: Any] = [
            "type": "message_start",
            "message": [
                "usage": [
                    "input_tokens": 300,
                    "cache_read_input_tokens": 1500,
                    "cache_creation_input_tokens": 200,
                    "output_tokens": 1
                ]
            ]
        ]

        let deltaChunk: [String: Any] = [
            "type": "message_delta",
            "usage": [
                "output_tokens": 420
            ]
        ]

        let stopChunk: [String: Any] = [
            "type": "message_stop"
        ]

        #expect(accumulator.consume(json: startChunk).isEmpty)
        #expect(accumulator.consume(json: deltaChunk).isEmpty)

        let stopEvents = accumulator.consume(json: stopChunk)
        #expect(stopEvents.count == 1)

        guard case let .usage(usage)? = stopEvents.first else {
            Issue.record("Expected .usage event on message_stop")
            return
        }

        // Нормализация OTel GenAI: inputTokens = uncached (300) + cacheRead (1500) + cacheCreation (200) = 2000
        #expect(usage.inputTokens == 2000)
        #expect(usage.cacheReadInputTokens == 1500)
        #expect(usage.cacheCreationInputTokens == 200)
        #expect(usage.uncachedInputTokens == 300)
        #expect(usage.outputTokens == 420)
        #expect(usage.cacheHitPercentage == 75)
        #expect(usage.reasoningOutputTokens == 0)

        // Повторный flushFinishedToolCalls не должен дублировать событие .usage
        let flushed = accumulator.flushFinishedToolCalls()
        #expect(flushed.isEmpty)
    }

    @Test("AC-5: Anthropic flushFinishedToolCalls emits usage if message_stop was missing")
    func anthropicFlushEmitsUsageWhenStopMissing() throws {
        var accumulator = AnthropicToolWireCodec.StreamAccumulator()

        let startChunk: [String: Any] = [
            "type": "message_start",
            "message": [
                "usage": [
                    "input_tokens": 100,
                    "cache_read_input_tokens": 0,
                    "cache_creation_input_tokens": 0
                ]
            ]
        ]

        let deltaChunk: [String: Any] = [
            "type": "message_delta",
            "usage": [
                "output_tokens": 50
            ]
        ]

        _ = accumulator.consume(json: startChunk)
        _ = accumulator.consume(json: deltaChunk)

        // Поток завершился без message_stop — flush обязан выдать usage
        let flushed = accumulator.flushFinishedToolCalls()
        #expect(flushed.count == 1)

        guard case let .usage(usage)? = flushed.first else {
            Issue.record("Expected .usage in flush")
            return
        }

        #expect(usage.inputTokens == 100)
        #expect(usage.outputTokens == 50)
    }

    // MARK: - 3. ContextGraphTokenEstimator Tests (AC-1)

    @Test("AC-1: ContextGraphTokenEstimator enriches nodes and snapshot with deterministic token weights")
    func contextGraphTokenEstimatorEnrichesWeights() throws {
        let rootNode = ContextGraphNodeDescriptor(
            id: TestTokens.rootNodeID,
            fileStem: "index",
            kind: .index,
            layer: .crossCutting,
            title: "index.md",
            summaryText: "Root map of architecture",
            markdownBody: "# Architecture Index\nDetailed root content",
            updatedAt: "2026-11-09",
            tags: ["index"],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/index.md",
            relativeDisplayPath: ".context/index.md"
        )

        let modNode = ContextGraphNodeDescriptor(
            id: TestTokens.modNodeID,
            fileStem: "mod-core-runtime",
            kind: .module,
            layer: .core,
            title: "Core Runtime",
            summaryText: "Core runtime execution module",
            markdownBody: "## Core Runtime\nActor-isolated kernel logic",
            updatedAt: "2026-11-09",
            tags: ["runtime"],
            sourceFiles: ["Core/Runtime/Kernel.swift"],
            missingSourceFiles: [],
            relations: [
                ContextRelationEdge(
                    kind: .exposes,
                    rawTarget: TestTokens.conNodeID,
                    resolvedNodeID: TestTokens.conNodeID,
                    isBroken: false
                )
            ],
            astSymbols: [
                SwiftASTSymbolDescriptor(
                    kind: .structDecl,
                    name: "AgentKernel",
                    inheritanceTypes: ["Sendable"],
                    relativeFilePath: "Core/Runtime/Kernel.swift",
                    lineNumber: 12
                )
            ],
            validationIssues: [],
            canonicalFilePath: "/tmp/mod-core-runtime.md",
            relativeDisplayPath: ".context/entities/modules/mod-core-runtime.md"
        )

        let conNode = ContextGraphNodeDescriptor(
            id: TestTokens.conNodeID,
            fileStem: "con-core-runtime",
            kind: .contract,
            layer: .core,
            title: "Core Runtime Contract",
            summaryText: "Specification contract for runtime",
            markdownBody: "## Core Runtime Contract\nStrict verification criteria",
            updatedAt: "2026-11-09",
            tags: ["contract"],
            sourceFiles: ["Domain/KernelContracts.swift"],
            missingSourceFiles: [],
            relations: [
                ContextRelationEdge(
                    kind: .implements,
                    rawTarget: TestTokens.modNodeID,
                    resolvedNodeID: TestTokens.modNodeID,
                    isBroken: false
                )
            ],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/con-core-runtime.md",
            relativeDisplayPath: ".context/entities/contracts/con-core-runtime.md"
        )

        let initialSnapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [
                TestTokens.rootNodeID: rootNode,
                TestTokens.modNodeID: modNode,
                TestTokens.conNodeID: conNode
            ],
            orderedNodes: [modNode, conNode],
            untrackedSwiftRelativePaths: [],
            unindexedNodeIDs: [],
            techStack: [
                TechStackItemDescriptor(
                    id: "swiftui",
                    name: "SwiftUI",
                    category: .uiFramework,
                    evidenceSummary: "import SwiftUI"
                )
            ]
        )

        // 800 байт -> (800 + 3) / 4 = 200 токенов
        // 1200 байт -> (1200 + 3) / 4 = 300 токенов
        // 600 байт -> (600 + 3) / 4 = 150 токенов
        let rawBytesByNodeID: [String: Int] = [
            TestTokens.rootNodeID: 800,
            TestTokens.modNodeID: 1200,
            TestTokens.conNodeID: 600
        ]

        let enriched = ContextGraphTokenEstimator.enrich(
            snapshot: initialSnapshot,
            rawBytesByNodeID: rawBytesByNodeID
        )

        // Проверка markdownTokens для каждого узла
        #expect(enriched.rootIndexNode?.markdownTokens == 200)
        #expect(enriched.nodesByID[TestTokens.modNodeID]?.markdownTokens == 300)
        #expect(enriched.nodesByID[TestTokens.conNodeID]?.markdownTokens == 150)

        // querySliceTokens >= markdownTokens (срез содержит соседние узлы, AST и XML-теги)
        #expect((enriched.rootIndexNode?.querySliceTokens ?? 0) >= (enriched.rootIndexNode?.markdownTokens ?? 0))
        for node in enriched.orderedNodes {
            #expect(node.querySliceTokens >= node.markdownTokens)
        }

        // Проверка агрегированных метрик слепка
        #expect(enriched.systemPromptIndexTokens > 0)
        #expect(enriched.indexMarkdownTokens == 200)
        #expect(enriched.totalMarkdownTokens == 200 + 300 + 150)
    }
}

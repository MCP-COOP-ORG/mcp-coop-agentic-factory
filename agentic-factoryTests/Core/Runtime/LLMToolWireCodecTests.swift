//
//  LLMToolWireCodecTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты сетевых кодеков OpenAIToolWireCodec и AnthropicToolWireCodec: сериализация схем инструментов, результатов .tool и потоковая сборка фрагментированных SSE вызовов tool_calls / input_json_delta (AC-3)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("OpenAI & Anthropic Tool Wire Codecs SDD Tests (AC-3)", .serialized)
struct LLMToolWireCodecTests {
    private static let sampleModel = LLMModelDescriptor(
        title: "Test Model",
        provider: "OpenRouter",
        modelIdentifier: "openai/gpt-4.1"
    )
    private static let sampleAPIKey = "sk-test-key"
    private static let sampleCallID = "call_abc123"
    private static let anthropicCallID = "toolu_01xyz"

    @Test("AC-3: OpenAIToolWireCodec encodes tools and tool_result messages and accumulates fragmented SSE delta.tool_calls")
    func openAICodecEncodesAndAccumulatesToolCalls() throws {
        let toolCall = AgentToolCall(
            id: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: #"{"path":"README.md"}"#
        )
        let toolResult = AgentToolResult(
            toolCallID: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            content: "1: # Hello",
            isError: false
        )

        let request = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: "Read README"),
                LLMChatMessage(role: .agent, content: "", toolCalls: [toolCall]),
                LLMChatMessage.toolResult(toolResult)
            ],
            systemPrompt: "System prompt",
            tools: [AgentToolKind.readFile.defaultDefinition]
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let tools = try #require(json["tools"] as? [[String: Any]])
        #expect(tools.count == 1)

        let messages = try #require(json["messages"] as? [[String: Any]])
        #expect(messages.count == 4)
        #expect(messages[2]["role"] as? String == "assistant")
        #expect((messages[2]["tool_calls"] as? [[String: Any]])?.count == 1)
        #expect(messages[3]["role"] as? String == "tool")
        #expect(messages[3]["tool_call_id"] as? String == Self.sampleCallID)

        // Потоковая сборка фрагментированных SSE чанков delta.tool_calls
        var accumulator = OpenAIToolWireCodec.StreamAccumulator()
        let chunk1: [String: Any] = [
            "choices": [[
                "delta": [
                    "content": "Checking file...",
                    "tool_calls": [[
                        "index": 0,
                        "id": Self.sampleCallID,
                        "function": ["name": "read_file", "arguments": #"{"pa"#]
                    ]]
                ]
            ]]
        ]
        let chunk2: [String: Any] = [
            "choices": [[
                "delta": [
                    "tool_calls": [[
                        "index": 0,
                        "function": ["arguments": #"th":"Package.swift"}"#]
                    ]]
                ]
            ]]
        ]

        let events1 = accumulator.consume(json: chunk1)
        #expect(events1 == [.textDelta("Checking file...")])

        let events2 = accumulator.consume(json: chunk2)
        #expect(events2.isEmpty)

        let flushed = accumulator.flushFinishedToolCalls()
        #expect(flushed == [
            .toolCall(AgentToolCall(
                id: Self.sampleCallID,
                toolName: "read_file",
                argumentsJSON: #"{"path":"Package.swift"}"#
            ))
        ])
    }

    @Test("AC-3: AnthropicToolWireCodec encodes input_schema and tool_result blocks and accumulates SSE input_json_delta")
    func anthropicCodecEncodesAndAccumulatesToolUseBlocks() throws {
        let toolCall = AgentToolCall(
            id: Self.anthropicCallID,
            toolName: AgentToolKind.editFile.rawValue,
            argumentsJSON: #"{"path":"main.swift","target":"old","replacement":"new"}"#
        )
        let toolResult = AgentToolResult(
            toolCallID: Self.anthropicCallID,
            toolName: AgentToolKind.editFile.rawValue,
            content: "Successfully updated main.swift",
            isError: false
        )

        let request = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: "Edit main.swift"),
                LLMChatMessage(role: .agent, content: "Applying edit", toolCalls: [toolCall]),
                LLMChatMessage.toolResult(toolResult)
            ],
            systemPrompt: "Anthropic system",
            tools: [AgentToolKind.editFile.defaultDefinition]
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: 4096)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let tools = try #require(json["tools"] as? [[String: Any]])
        #expect(tools.first?["name"] as? String == AgentToolKind.editFile.rawValue)
        #expect(tools.first?["input_schema"] != nil)

        var accumulator = AnthropicToolWireCodec.StreamAccumulator()
        let startEvent: [String: Any] = [
            "type": "content_block_start",
            "index": 1,
            "content_block": [
                "type": "tool_use",
                "id": Self.anthropicCallID,
                "name": "run_command"
            ]
        ]
        let deltaEvent1: [String: Any] = [
            "type": "content_block_delta",
            "index": 1,
            "delta": [
                "type": "input_json_delta",
                "partial_json": #"{"command":"#
            ]
        ]
        let deltaEvent2: [String: Any] = [
            "type": "content_block_delta",
            "index": 1,
            "delta": [
                "type": "input_json_delta",
                "partial_json": #""swift --version"}"#
            ]
        ]
        let stopEvent: [String: Any] = [
            "type": "content_block_stop",
            "index": 1
        ]

        #expect(accumulator.consume(json: startEvent).isEmpty)
        #expect(accumulator.consume(json: deltaEvent1).isEmpty)
        #expect(accumulator.consume(json: deltaEvent2).isEmpty)

        let stopEmitted = accumulator.consume(json: stopEvent)
        #expect(stopEmitted == [
            .toolCall(AgentToolCall(
                id: Self.anthropicCallID,
                toolName: "run_command",
                argumentsJSON: #"{"command":"swift --version"}"#
            ))
        ])
    }
}

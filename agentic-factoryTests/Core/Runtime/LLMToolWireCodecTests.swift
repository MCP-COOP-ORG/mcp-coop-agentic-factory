//
//  LLMToolWireCodecTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты сетевых кодеков OpenAIToolWireCodec и AnthropicToolWireCodec: сериализация схем инструментов, результатов .tool и потоковая сборка фрагментированных SSE вызовов tool_calls / input_json_delta (AC-3 / Zero Magic Tokens)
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
    private static let sampleSystemPrompt = "System prompt"
    private static let readPromptText = "Read README"
    private static let editPromptText = "Edit main.swift"
    private static let assistantApplyingEditText = "Applying edit"
    private static let streamCheckingFileText = "Checking file..."
    private static let readArgumentsJSON = #"{"path":"README.md"}"#
    private static let readToolOutput = "1: # Hello"
    private static let partialArgsPart1 = #"{"pa"#
    private static let partialArgsPart2 = #"th":"Package.swift"}"#
    private static let expectedAssembledArgs = #"{"path":"Package.swift"}"#
    private static let editArgumentsJSON = #"{"path":"main.swift","target":"old","replacement":"new"}"#
    private static let editToolOutput = "Successfully updated main.swift"
    private static let anthropicMaxTokens = 4096
    private static let anthropicPartialPart1 = #"{"command":"#
    private static let anthropicPartialPart2 = #""swift --version"}"#
    private static let expectedAnthropicCommandArgs = #"{"command":"swift --version"}"#

    private static let choicesKey = "choices"
    private static let toolCallsKey = "tool_calls"
    private static let toolCallIDKey = "tool_call_id"
    private static let functionKey = "function"
    private static let argumentsKey = "arguments"
    private static let inputSchemaKey = "input_schema"
    private static let contentBlockKey = "content_block"
    private static let partialJSONKey = "partial_json"
    private static let contentBlockStartType = "content_block_start"
    private static let contentBlockDeltaType = "content_block_delta"
    private static let contentBlockStopType = "content_block_stop"
    private static let toolUseBlockType = "tool_use"
    private static let inputJSONDeltaType = "input_json_delta"
    private static let firstToolIndex = 0
    private static let anthropicBlockIndex = 1
    private static let expectedOpenAIMessageCount = 4

    @Test("AC-3: OpenAIToolWireCodec encodes tools and tool_result messages and accumulates fragmented SSE delta.tool_calls")
    func openAICodecEncodesAndAccumulatesToolCalls() throws {
        let toolCall = AgentToolCall(
            id: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: Self.readArgumentsJSON
        )
        let toolResult = AgentToolResult(
            toolCallID: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            content: Self.readToolOutput,
            isError: false
        )

        let request = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: Self.readPromptText),
                LLMChatMessage(role: .agent, content: "", toolCalls: [toolCall]),
                LLMChatMessage.toolResult(toolResult)
            ],
            systemPrompt: Self.sampleSystemPrompt,
            tools: [AgentToolKind.readFile.defaultDefinition]
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        #expect(tools.count == 1)

        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == Self.expectedOpenAIMessageCount)
        #expect(messages[2][AgentToolTokens.wireRoleKey] as? String == AgentToolTokens.wireAssistantRole)
        #expect((messages[2][Self.toolCallsKey] as? [[String: Any]])?.count == 1)
        #expect(messages[3][AgentToolTokens.wireRoleKey] as? String == AgentToolTokens.wireToolRole)
        #expect(messages[3][Self.toolCallIDKey] as? String == Self.sampleCallID)

        // Потоковая сборка фрагментированных SSE чанков delta.tool_calls
        var accumulator = OpenAIToolWireCodec.StreamAccumulator()
        let chunk1: [String: Any] = [
            Self.choicesKey: [[
                AgentToolTokens.wireDeltaKey: [
                    AgentToolTokens.wireContentKey: Self.streamCheckingFileText,
                    Self.toolCallsKey: [[
                        AgentToolTokens.wireIndexKey: Self.firstToolIndex,
                        AgentToolTokens.wireIDKey: Self.sampleCallID,
                        Self.functionKey: [
                            AgentToolTokens.wireNameKey: AgentToolKind.readFile.rawValue,
                            Self.argumentsKey: Self.partialArgsPart1
                        ]
                    ]]
                ]
            ]]
        ]
        let chunk2: [String: Any] = [
            Self.choicesKey: [[
                AgentToolTokens.wireDeltaKey: [
                    Self.toolCallsKey: [[
                        AgentToolTokens.wireIndexKey: Self.firstToolIndex,
                        Self.functionKey: [Self.argumentsKey: Self.partialArgsPart2]
                    ]]
                ]
            ]]
        ]

        let events1 = accumulator.consume(json: chunk1)
        #expect(events1 == [.textDelta(Self.streamCheckingFileText)])

        let events2 = accumulator.consume(json: chunk2)
        #expect(events2.isEmpty)

        let flushed = accumulator.flushFinishedToolCalls()
        #expect(flushed == [
            .toolCall(AgentToolCall(
                id: Self.sampleCallID,
                toolName: AgentToolKind.readFile.rawValue,
                argumentsJSON: Self.expectedAssembledArgs
            ))
        ])
    }

    @Test("AC-3: AnthropicToolWireCodec encodes input_schema and tool_result blocks and accumulates SSE input_json_delta")
    func anthropicCodecEncodesAndAccumulatesToolUseBlocks() throws {
        let toolCall = AgentToolCall(
            id: Self.anthropicCallID,
            toolName: AgentToolKind.editFile.rawValue,
            argumentsJSON: Self.editArgumentsJSON
        )
        let toolResult = AgentToolResult(
            toolCallID: Self.anthropicCallID,
            toolName: AgentToolKind.editFile.rawValue,
            content: Self.editToolOutput,
            isError: false
        )

        let request = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: Self.editPromptText),
                LLMChatMessage(role: .agent, content: Self.assistantApplyingEditText, toolCalls: [toolCall]),
                LLMChatMessage.toolResult(toolResult)
            ],
            systemPrompt: Self.sampleSystemPrompt,
            tools: [AgentToolKind.editFile.defaultDefinition]
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(
            for: request,
            maxTokens: Self.anthropicMaxTokens
        )
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        #expect(tools.first?[AgentToolTokens.wireNameKey] as? String == AgentToolKind.editFile.rawValue)
        #expect(tools.first?[Self.inputSchemaKey] != nil)

        var accumulator = AnthropicToolWireCodec.StreamAccumulator()
        let startEvent: [String: Any] = [
            AgentToolTokens.schemaTypeKey: Self.contentBlockStartType,
            AgentToolTokens.wireIndexKey: Self.anthropicBlockIndex,
            Self.contentBlockKey: [
                AgentToolTokens.schemaTypeKey: Self.toolUseBlockType,
                AgentToolTokens.wireIDKey: Self.anthropicCallID,
                AgentToolTokens.wireNameKey: AgentToolKind.runCommand.rawValue
            ]
        ]
        let deltaEvent1: [String: Any] = [
            AgentToolTokens.schemaTypeKey: Self.contentBlockDeltaType,
            AgentToolTokens.wireIndexKey: Self.anthropicBlockIndex,
            AgentToolTokens.wireDeltaKey: [
                AgentToolTokens.schemaTypeKey: Self.inputJSONDeltaType,
                Self.partialJSONKey: Self.anthropicPartialPart1
            ]
        ]
        let deltaEvent2: [String: Any] = [
            AgentToolTokens.schemaTypeKey: Self.contentBlockDeltaType,
            AgentToolTokens.wireIndexKey: Self.anthropicBlockIndex,
            AgentToolTokens.wireDeltaKey: [
                AgentToolTokens.schemaTypeKey: Self.inputJSONDeltaType,
                Self.partialJSONKey: Self.anthropicPartialPart2
            ]
        ]
        let stopEvent: [String: Any] = [
            AgentToolTokens.schemaTypeKey: Self.contentBlockStopType,
            AgentToolTokens.wireIndexKey: Self.anthropicBlockIndex
        ]

        #expect(accumulator.consume(json: startEvent).isEmpty)
        #expect(accumulator.consume(json: deltaEvent1).isEmpty)
        #expect(accumulator.consume(json: deltaEvent2).isEmpty)

        let stopEmitted = accumulator.consume(json: stopEvent)
        #expect(stopEmitted == [
            .toolCall(AgentToolCall(
                id: Self.anthropicCallID,
                toolName: AgentToolKind.runCommand.rawValue,
                argumentsJSON: Self.expectedAnthropicCommandArgs
            ))
        ])
    }
}

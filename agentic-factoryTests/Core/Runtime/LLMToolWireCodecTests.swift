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
    private static let geminiModel = LLMModelDescriptor(
        title: "Gemini 3.1 Flash-Lite",
        provider: "Google Gemini",
        modelIdentifier: "gemini-3.1-flash-lite"
    )
    private static let sampleThoughtSignature = "CvcQAdHtim/pKv/c0ClPFkYA=="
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

    @Test("AC-3: OpenAIToolWireCodec round-trips Gemini thought_signature, injects skip_thought_signature_validator on cross-model fallback to Gemini, and strips extra_content for non-Gemini models")
    func geminiThoughtSignatureRoundTripAndCrossModelFallback() throws {
        // 1. Потоковое извлечение extra_content.google.thought_signature из SSE ответа Gemini 3.x
        var accumulator = OpenAIToolWireCodec.StreamAccumulator()
        let geminiSSEChunk: [String: Any] = [
            Self.choicesKey: [[
                AgentToolTokens.wireDeltaKey: [
                    Self.toolCallsKey: [[
                        AgentToolTokens.wireIndexKey: Self.firstToolIndex,
                        AgentToolTokens.wireIDKey: Self.sampleCallID,
                        Self.functionKey: [
                            AgentToolTokens.wireNameKey: AgentToolKind.readFile.rawValue,
                            Self.argumentsKey: Self.readArgumentsJSON
                        ],
                        AgentToolTokens.wireExtraContentKey: [
                            AgentToolTokens.wireGoogleVendorKey: [
                                AgentToolTokens.wireThoughtSignatureSnakeKey: Self.sampleThoughtSignature
                            ]
                        ]
                    ]]
                ]
            ]]
        ]

        _ = accumulator.consume(json: geminiSSEChunk)
        let flushed = accumulator.flushFinishedToolCalls()
        let expectedSignedCall = AgentToolCall(
            id: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: Self.readArgumentsJSON,
            thoughtSignature: Self.sampleThoughtSignature
        )
        #expect(flushed == [.toolCall(expectedSignedCall)])

        // 2. Round-Trip обратно в Gemini 3.1: подпись обязана сохраниться в extra_content.google.thought_signature
        let geminiRequest = LLMChatRequest(
            model: Self.geminiModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: Self.readPromptText),
                LLMChatMessage(role: .agent, content: "", toolCalls: [expectedSignedCall])
            ]
        )
        let geminiBodyData = try OpenAIToolWireCodec.encodeRequestBody(for: geminiRequest)
        let geminiJSON = try #require(try JSONSerialization.jsonObject(with: geminiBodyData) as? [String: Any])
        let geminiMessages = try #require(geminiJSON[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let geminiToolCalls = try #require(geminiMessages[1][Self.toolCallsKey] as? [[String: Any]])
        let extraContent = try #require(geminiToolCalls[0][AgentToolTokens.wireExtraContentKey] as? [String: Any])
        let googleDict = try #require(extraContent[AgentToolTokens.wireGoogleVendorKey] as? [String: Any])
        #expect(googleDict[AgentToolTokens.wireThoughtSignatureSnakeKey] as? String == Self.sampleThoughtSignature)

        // 3. Кросс-модельный фолбэк (например, шаг 1 без подписи от OpenAI/DeepSeek -> шаг 2 на Gemini):
        // автоматически подставляется официальный сентинел skip_thought_signature_validator
        let unsignedCall = AgentToolCall(
            id: Self.sampleCallID,
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: Self.readArgumentsJSON,
            thoughtSignature: nil
        )
        let fallbackToGeminiRequest = LLMChatRequest(
            model: Self.geminiModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: Self.readPromptText),
                LLMChatMessage(role: .agent, content: "", toolCalls: [unsignedCall])
            ]
        )
        let fallbackBodyData = try OpenAIToolWireCodec.encodeRequestBody(for: fallbackToGeminiRequest)
        let fallbackJSON = try #require(try JSONSerialization.jsonObject(with: fallbackBodyData) as? [String: Any])
        let fallbackMessages = try #require(fallbackJSON[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let fallbackToolCalls = try #require(fallbackMessages[1][Self.toolCallsKey] as? [[String: Any]])
        let fallbackExtra = try #require(fallbackToolCalls[0][AgentToolTokens.wireExtraContentKey] as? [String: Any])
        let fallbackGoogle = try #require(fallbackExtra[AgentToolTokens.wireGoogleVendorKey] as? [String: Any])
        #expect(fallbackGoogle[AgentToolTokens.wireThoughtSignatureSnakeKey] as? String == AgentToolTokens.geminiSkipThoughtSignatureSentinel)

        // 4. Отправка подписанного вызова в не-Gemini модель (например, openai/gpt-4.1): extra_content не отправляется
        let nonGeminiRequest = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: Self.readPromptText),
                LLMChatMessage(role: .agent, content: "", toolCalls: [expectedSignedCall])
            ]
        )
        let nonGeminiBodyData = try OpenAIToolWireCodec.encodeRequestBody(for: nonGeminiRequest)
        let nonGeminiJSON = try #require(try JSONSerialization.jsonObject(with: nonGeminiBodyData) as? [String: Any])
        let nonGeminiMessages = try #require(nonGeminiJSON[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let nonGeminiToolCalls = try #require(nonGeminiMessages[1][Self.toolCallsKey] as? [[String: Any]])
        #expect(nonGeminiToolCalls[0][AgentToolTokens.wireExtraContentKey] == nil)
    }

    @Test("AC-6: OpenAIToolWireCodec and AnthropicToolWireCodec encode multimodal imageAttachments as native Vision content blocks")
    func multimodalImageAttachmentsEncodingInBothWireCodecs() throws {
        let imageAttachment = LLMChatImageAttachment(
            fileName: "screenshot.png",
            mimeType: SessionArtifactPromptSyntaxTokens.mimeTypePNG,
            base64Data: "iVBORw0KGgoAAAANSUhEUg=="
        )
        let request = LLMChatRequest(
            model: Self.sampleModel,
            apiKey: Self.sampleAPIKey,
            messages: [
                LLMChatMessage(
                    role: .user,
                    content: Self.readPromptText,
                    imageAttachments: [imageAttachment]
                )
            ]
        )

        // 1. OpenAI-compatible Vision: content = [ {type: "text", ...}, {type: "image_url", image_url: {url: "data:image/png;base64,..."}} ]
        let openAIData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let openAIJSON = try #require(try JSONSerialization.jsonObject(with: openAIData) as? [String: Any])
        let openAIMessages = try #require(openAIJSON[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let openAIContent = try #require(openAIMessages[0][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(openAIContent.count == 2)
        #expect(openAIContent[0][AgentToolTokens.schemaTypeKey] as? String == "text")
        #expect(openAIContent[1][AgentToolTokens.schemaTypeKey] as? String == "image_url")
        let imageURLDict = try #require(openAIContent[1]["image_url"] as? [String: Any])
        #expect((imageURLDict["url"] as? String)?.hasPrefix("data:image/png;base64,") == true)

        // 2. Anthropic Messages Vision: content = [ {type: "image", source: {type: "base64", media_type: "image/png", data: ...}}, {type: "text", ...} ]
        let anthropicData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: Self.anthropicMaxTokens)
        let anthropicJSON = try #require(try JSONSerialization.jsonObject(with: anthropicData) as? [String: Any])
        let anthropicMessages = try #require(anthropicJSON[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        let anthropicContent = try #require(anthropicMessages[0][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(anthropicContent.count == 2)
        #expect(anthropicContent[0][AgentToolTokens.schemaTypeKey] as? String == "image")
        let sourceDict = try #require(anthropicContent[0]["source"] as? [String: Any])
        #expect(sourceDict["media_type"] as? String == SessionArtifactPromptSyntaxTokens.mimeTypePNG)
        #expect(sourceDict["data"] as? String == imageAttachment.base64Data)
        #expect(anthropicContent[1][AgentToolTokens.schemaTypeKey] as? String == "text")
    }
}

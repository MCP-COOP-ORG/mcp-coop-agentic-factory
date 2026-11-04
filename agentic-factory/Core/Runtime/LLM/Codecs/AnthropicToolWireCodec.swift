//
//  AnthropicToolWireCodec.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Кодек сериализации запросов с поддержкой tools / tool_use / tool_result и потокового парсинга SSE input_json_delta для протокола Anthropic Messages (SDD AC-3 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Кодек формирования JSON-тела запроса и сборки потоковых блоков `tool_use` для протокола `.anthropicMessages` (`AC-3`).
nonisolated public enum AnthropicToolWireCodec: Sendable {
    private enum Keys {
        static let model = "model"
        static let maxTokens = "max_tokens"
        static let stream = "stream"
        static let system = "system"
        static let messages = "messages"
        static let tools = "tools"
        static let role = "role"
        static let content = "content"
        static let type = "type"
        static let id = "id"
        static let name = "name"
        static let input = "input"
        static let description = "description"
        static let inputSchema = "input_schema"
        static let properties = "properties"
        static let required = "required"
        static let toolUseID = "tool_use_id"
        static let isError = "is_error"
        static let index = "index"
        static let contentBlock = "content_block"
        static let delta = "delta"
        static let text = "text"
        static let partialJSON = "partial_json"

        static let userRole = "user"
        static let assistantRole = "assistant"
        static let textType = "text"
        static let toolUseType = "tool_use"
        static let toolResultType = "tool_result"
        static let contentBlockStartEvent = "content_block_start"
        static let contentBlockDeltaEvent = "content_block_delta"
        static let contentBlockStopEvent = "content_block_stop"
        static let inputJSONDeltaType = "input_json_delta"
        static let fallbackCallIDPrefix = "toolu_"
        static let emptyJSONObject = "{}"
    }

    /// Сериализует `LLMChatRequest` в JSON `Data` для эндпоинта `POST /v1/messages` (`AC-3`).
    public static func encodeRequestBody(
        for request: LLMChatRequest,
        maxTokens: Int
    ) throws -> Data {
        var messagesArray: [[String: Any]] = []

        for msg in request.messages {
            if let toolCallID = msg.toolCallID {
                let resultBlock: [String: Any] = [
                    Keys.type: Keys.toolResultType,
                    Keys.toolUseID: toolCallID,
                    Keys.content: msg.content,
                    Keys.isError: msg.isToolError
                ]
                messagesArray.append([
                    Keys.role: Keys.userRole,
                    Keys.content: [resultBlock]
                ])
            } else if !msg.toolCalls.isEmpty {
                var blocks: [[String: Any]] = []
                if let text = msg.content.trimmedNonEmpty {
                    blocks.append([
                        Keys.type: Keys.textType,
                        Keys.text: text
                    ])
                }
                for call in msg.toolCalls {
                    let parsedInput = (call.argumentsJSON.data(using: .utf8))
                        .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                    blocks.append([
                        Keys.type: Keys.toolUseType,
                        Keys.id: call.id,
                        Keys.name: call.toolName,
                        Keys.input: parsedInput
                    ])
                }
                messagesArray.append([
                    Keys.role: Keys.assistantRole,
                    Keys.content: blocks
                ])
            } else {
                let wireRole = (msg.role == .user) ? Keys.userRole : Keys.assistantRole
                messagesArray.append([
                    Keys.role: wireRole,
                    Keys.content: msg.content
                ])
            }
        }

        var body: [String: Any] = [
            Keys.model: request.model.modelIdentifier,
            Keys.maxTokens: maxTokens,
            Keys.stream: true,
            Keys.messages: messagesArray
        ]

        if let systemPrompt = request.systemPrompt?.trimmedNonEmpty {
            body[Keys.system] = systemPrompt
        }

        if !request.tools.isEmpty {
            body[Keys.tools] = request.tools.map { encodeToolDefinition($0) }
        }

        return try JSONSerialization.data(withJSONObject: body)
    }

    private static func encodeToolDefinition(_ definition: AgentToolDefinition) -> [String: Any] {
        [
            Keys.name: definition.name,
            Keys.description: definition.description,
            Keys.inputSchema: definition.inputSchemaDictionary
        ]
    }

    // MARK: - Потоковый аккумулятор SSE блоков tool_use / input_json_delta

    /// Состояние накопления блоков `tool_use` и `input_json_delta` в рамках одного SSE-потока Anthropic (`AC-3`).
    public struct StreamAccumulator: Sendable {
        private struct PartialToolUse: Sendable {
            var id: String
            var name: String
            var argumentsJSON: String = ""
        }

        private var activeToolBlocksByIndex: [Int: PartialToolUse] = [:]

        public init() {}

        /// Обрабатывает JSON-объект одной строки `data:` протокола Anthropic SSE.
        public mutating func consume(json: [String: Any]) -> [LLMStreamEvent] {
            let eventType = (json[Keys.type] as? String) ?? ""
            let blockIndex = (json[Keys.index] as? Int) ?? 0

            switch eventType {
            case Keys.contentBlockStartEvent:
                if let block = json[Keys.contentBlock] as? [String: Any],
                   let blockType = block[Keys.type] as? String,
                   blockType == Keys.toolUseType,
                   let name = block[Keys.name] as? String {
                    let id = (block[Keys.id] as? String) ?? "\(Keys.fallbackCallIDPrefix)\(blockIndex)"
                    var initialJSON = ""
                    if let inputDict = block[Keys.input] as? [String: Any], !inputDict.isEmpty,
                       let data = try? JSONSerialization.data(withJSONObject: inputDict),
                       let str = String(data: data, encoding: .utf8) {
                        initialJSON = str
                    }
                    activeToolBlocksByIndex[blockIndex] = PartialToolUse(
                        id: id,
                        name: name,
                        argumentsJSON: initialJSON
                    )
                }
                return []

            case Keys.contentBlockDeltaEvent:
                guard let delta = json[Keys.delta] as? [String: Any] else { return [] }
                if let text = delta[Keys.text] as? String, !text.isEmpty {
                    return [.textDelta(text)]
                }
                if let deltaType = delta[Keys.type] as? String,
                   deltaType == Keys.inputJSONDeltaType,
                   let partial = delta[Keys.partialJSON] as? String {
                    activeToolBlocksByIndex[blockIndex]?.argumentsJSON += partial
                }
                return []

            case Keys.contentBlockStopEvent:
                guard let finished = activeToolBlocksByIndex.removeValue(forKey: blockIndex) else {
                    return []
                }
                let resolvedArgs = finished.argumentsJSON.isEmpty ? Keys.emptyJSONObject : finished.argumentsJSON
                return [.toolCall(AgentToolCall(id: finished.id, toolName: finished.name, argumentsJSON: resolvedArgs))]

            default:
                if let delta = json[Keys.delta] as? [String: Any],
                   let text = delta[Keys.text] as? String, !text.isEmpty {
                    return [.textDelta(text)]
                }
                return []
            }
        }

        /// Финализирует незакрытые блоки `tool_use`, если поток завершился без `content_block_stop`.
        public mutating func flushFinishedToolCalls() -> [LLMStreamEvent] {
            guard !activeToolBlocksByIndex.isEmpty else { return [] }
            let sortedIndices = activeToolBlocksByIndex.keys.sorted()
            var events: [LLMStreamEvent] = []
            for idx in sortedIndices {
                guard let block = activeToolBlocksByIndex[idx] else { continue }
                let resolvedArgs = block.argumentsJSON.isEmpty ? Keys.emptyJSONObject : block.argumentsJSON
                events.append(.toolCall(AgentToolCall(id: block.id, toolName: block.name, argumentsJSON: resolvedArgs)))
            }
            activeToolBlocksByIndex.removeAll()
            return events
        }
    }
}

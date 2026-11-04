//
//  OpenAIToolWireCodec.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Кодек сериализации запросов с поддержкой tools / tool_calls и потокового парсинга SSE delta.tool_calls для протокола OpenAI-compatible (SDD AC-3 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Кодек формирования JSON-тела запроса и сборки потоковых `tool_calls` для протокола `.openAICompatible` (`AC-3`).
nonisolated public enum OpenAIToolWireCodec: Sendable {
    private enum Keys {
        static let model = "model"
        static let stream = "stream"
        static let messages = "messages"
        static let tools = "tools"
        static let role = "role"
        static let content = "content"
        static let toolCalls = "tool_calls"
        static let toolCallID = "tool_call_id"
        static let id = "id"
        static let index = "index"
        static let type = "type"
        static let function = "function"
        static let name = "name"
        static let arguments = "arguments"
        static let description = "description"
        static let parameters = "parameters"
        static let properties = "properties"
        static let required = "required"
        static let choices = "choices"
        static let delta = "delta"
        static let message = "message"

        static let systemRole = "system"
        static let userRole = "user"
        static let assistantRole = "assistant"
        static let toolRole = "tool"
        static let functionType = "function"
        static let fallbackCallIDPrefix = "call_"
        static let emptyJSONObject = "{}"
    }

    /// Сериализует `LLMChatRequest` в JSON `Data` для эндпоинта `POST /v1/chat/completions` (`AC-3`).
    public static func encodeRequestBody(for request: LLMChatRequest) throws -> Data {
        var messagesArray: [[String: Any]] = []

        if let systemPrompt = request.systemPrompt?.trimmedNonEmpty {
            messagesArray.append([
                Keys.role: Keys.systemRole,
                Keys.content: systemPrompt
            ])
        }

        for msg in request.messages {
            if let toolCallID = msg.toolCallID {
                messagesArray.append([
                    Keys.role: Keys.toolRole,
                    Keys.toolCallID: toolCallID,
                    Keys.content: msg.content
                ])
            } else if !msg.toolCalls.isEmpty {
                let encodedCalls: [[String: Any]] = msg.toolCalls.map { call in
                    [
                        Keys.id: call.id,
                        Keys.type: Keys.functionType,
                        Keys.function: [
                            Keys.name: call.toolName,
                            Keys.arguments: call.argumentsJSON
                        ]
                    ]
                }
                messagesArray.append([
                    Keys.role: Keys.assistantRole,
                    Keys.content: msg.content,
                    Keys.toolCalls: encodedCalls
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
            Keys.stream: true,
            Keys.messages: messagesArray
        ]

        if !request.tools.isEmpty {
            body[Keys.tools] = request.tools.map { encodeToolDefinition($0) }
        }

        return try JSONSerialization.data(withJSONObject: body)
    }

    private static func encodeToolDefinition(_ definition: AgentToolDefinition) -> [String: Any] {
        [
            Keys.type: Keys.functionType,
            Keys.function: [
                Keys.name: definition.name,
                Keys.description: definition.description,
                Keys.parameters: definition.inputSchemaDictionary
            ]
        ]
    }

    // MARK: - Потоковый аккумулятор SSE фрагментов delta.tool_calls

    /// Состояние накопления фрагментированных вызовов инструментов в рамках одного SSE-потока OpenAI (`AC-3`).
    public struct StreamAccumulator: Sendable {
        private struct PartialCall: Sendable {
            var id: String = ""
            var name: String = ""
            var arguments: String = ""
        }

        private var partialCallsByIndex: [Int: PartialCall] = [:]

        public init() {}

        /// Обрабатывает JSON-объект одной строки `data:` и возвращает готовые текстовые дельты или одиночные вызовы.
        public mutating func consume(json: [String: Any]) -> [LLMStreamEvent] {
            guard let choices = json[Keys.choices] as? [[String: Any]],
                  let firstChoice = choices.first else {
                return []
            }

            var events: [LLMStreamEvent] = []

            if let delta = firstChoice[Keys.delta] as? [String: Any] {
                if let content = delta[Keys.content] as? String, !content.isEmpty {
                    events.append(.textDelta(content))
                }
                if let toolCalls = delta[Keys.toolCalls] as? [[String: Any]] {
                    for (pos, rawCall) in toolCalls.enumerated() {
                        let idx = (rawCall[Keys.index] as? Int) ?? pos
                        var entry = partialCallsByIndex[idx] ?? PartialCall()
                        if let id = rawCall[Keys.id] as? String, !id.isEmpty {
                            entry.id = id
                        }
                        if let fn = rawCall[Keys.function] as? [String: Any] {
                            if let name = fn[Keys.name] as? String, !name.isEmpty {
                                entry.name += name
                            }
                            if let args = fn[Keys.arguments] as? String, !args.isEmpty {
                                entry.arguments += args
                            }
                        }
                        partialCallsByIndex[idx] = entry
                    }
                }
            } else if let message = firstChoice[Keys.message] as? [String: Any] {
                if let content = message[Keys.content] as? String, !content.isEmpty {
                    events.append(.textDelta(content))
                }
                if let toolCalls = message[Keys.toolCalls] as? [[String: Any]] {
                    for (pos, rawCall) in toolCalls.enumerated() {
                        if let fn = rawCall[Keys.function] as? [String: Any],
                           let name = fn[Keys.name] as? String, !name.isEmpty {
                            let id = (rawCall[Keys.id] as? String) ?? "\(Keys.fallbackCallIDPrefix)\(pos)"
                            let args = (fn[Keys.arguments] as? String) ?? Keys.emptyJSONObject
                            events.append(.toolCall(AgentToolCall(id: id, toolName: name, argumentsJSON: args)))
                        }
                    }
                }
            }

            return events
        }

        /// Финализирует и возвращает все накопленные `tool_calls` в порядке индексов по завершении SSE-потока.
        public mutating func flushFinishedToolCalls() -> [LLMStreamEvent] {
            guard !partialCallsByIndex.isEmpty else { return [] }
            let sortedIndices = partialCallsByIndex.keys.sorted()
            var result: [LLMStreamEvent] = []
            for idx in sortedIndices {
                guard let partial = partialCallsByIndex[idx],
                      !partial.name.isEmpty else { continue }
                let resolvedID = partial.id.isEmpty ? "\(Keys.fallbackCallIDPrefix)\(idx)" : partial.id
                let resolvedArgs = partial.arguments.isEmpty ? Keys.emptyJSONObject : partial.arguments
                result.append(.toolCall(AgentToolCall(id: resolvedID, toolName: partial.name, argumentsJSON: resolvedArgs)))
            }
            partialCallsByIndex.removeAll()
            return result
        }
    }
}

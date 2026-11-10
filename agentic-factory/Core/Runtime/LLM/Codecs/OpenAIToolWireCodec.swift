//
//  OpenAIToolWireCodec.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Кодек сериализации запросов с поддержкой tools / tool_calls и потокового парсинга SSE delta.tool_calls для протокола OpenAI-compatible (SDD AC-3 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Кодек формирования JSON-тела запроса и сборки потоковых `tool_calls` для протокола `.openAICompatible` (`AC-3`).
nonisolated public enum OpenAIToolWireCodec: Sendable {
    private enum Tokens {
        static let streamOptionsKey = "stream_options"
        static let includeUsageKey = "include_usage"
        static let usageKey = "usage"
        static let promptTokensKey = "prompt_tokens"
        static let completionTokensKey = "completion_tokens"
        static let promptTokensDetailsKey = "prompt_tokens_details"
        static let cachedTokensKey = "cached_tokens"
        static let promptCacheHitTokensKey = "prompt_cache_hit_tokens"
        static let cacheCreationInputTokensKey = "cache_creation_input_tokens"
        static let completionTokensDetailsKey = "completion_tokens_details"
        static let reasoningTokensKey = "reasoning_tokens"
    }

    private enum Keys {
        static let toolCalls = "tool_calls"
        static let toolCallID = "tool_call_id"
        static let function = "function"
        static let arguments = "arguments"
        static let parameters = "parameters"
        static let choices = "choices"
        static let message = "message"
        static let functionType = "function"
        static let fallbackCallIDPrefix = "call_"
        static let textPartType = "text"
        static let textKey = "text"
        static let imageURLPartType = "image_url"
        static let imageURLKey = "image_url"
        static let urlKey = "url"
        static let dataURIPrefix = "data:"
        static let dataURIBase64Infix = ";base64,"
    }

    /// Сериализует `LLMChatRequest` в JSON `Data` для эндпоинта `POST /v1/chat/completions` (`AC-3`).
    public static func encodeRequestBody(for request: LLMChatRequest) throws -> Data {
        var messagesArray: [[String: Any]] = []

        let isExplicitBreakpointEnabled = request.cacheHints?.isExplicitBreakpointEnabled ?? true
        let shouldInjectOpenRouter = isExplicitBreakpointEnabled
            && LLMPromptCacheWirePolicy.shouldInjectOpenRouterCacheControl(for: request.model)

        if let trimmedSystem = request.systemPrompt?.trimmedNonEmpty {
            let systemContent: Any
            if shouldInjectOpenRouter {
                systemContent = [
                    [
                        AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                        AgentCacheTokens.textBlockKey: trimmedSystem,
                        AgentCacheTokens.cacheControlKey: LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                    ]
                ]
            } else {
                systemContent = trimmedSystem
            }
            messagesArray.append([
                AgentToolTokens.wireRoleKey: AgentToolTokens.wireSystemRole,
                AgentToolTokens.wireContentKey: systemContent
            ])
        }

        let attachGeminiThoughtSignature = isGoogleGeminiModel(request.model)

        for msg in request.messages {
            if let toolCallID = msg.toolCallID {
                messagesArray.append([
                    AgentToolTokens.wireRoleKey: AgentToolTokens.wireToolRole,
                    Keys.toolCallID: toolCallID,
                    AgentToolTokens.wireContentKey: msg.content
                ])
            } else if !msg.toolCalls.isEmpty {
                let encodedCalls: [[String: Any]] = msg.toolCalls.map { call in
                    var callDict: [String: Any] = [
                        AgentToolTokens.wireIDKey: call.id,
                        AgentToolTokens.schemaTypeKey: Keys.functionType,
                        Keys.function: [
                            AgentToolTokens.wireNameKey: call.toolName,
                            Keys.arguments: call.argumentsJSON
                        ]
                    ]
                    if attachGeminiThoughtSignature {
                        let resolvedSignature = call.thoughtSignature?.trimmedNonEmpty
                            ?? AgentToolTokens.geminiSkipThoughtSignatureSentinel
                        callDict[AgentToolTokens.wireExtraContentKey] = [
                            AgentToolTokens.wireGoogleVendorKey: [
                                AgentToolTokens.wireThoughtSignatureSnakeKey: resolvedSignature
                            ]
                        ]
                    }
                    return callDict
                }
                messagesArray.append([
                    AgentToolTokens.wireRoleKey: AgentToolTokens.wireAssistantRole,
                    AgentToolTokens.wireContentKey: msg.content,
                    Keys.toolCalls: encodedCalls
                ])
            } else {
                let wireRole = (msg.role == .user) ? AgentToolTokens.wireUserRole : AgentToolTokens.wireAssistantRole
                if msg.imageAttachments.isEmpty {
                    messagesArray.append([
                        AgentToolTokens.wireRoleKey: wireRole,
                        AgentToolTokens.wireContentKey: msg.content
                    ])
                } else {
                    var contentParts: [[String: Any]] = []
                    if !msg.content.isEmpty {
                        contentParts.append([
                            AgentToolTokens.schemaTypeKey: Keys.textPartType,
                            Keys.textKey: msg.content
                        ])
                    }
                    for image in msg.imageAttachments {
                        let dataURI = "\(Keys.dataURIPrefix)\(image.mimeType)\(Keys.dataURIBase64Infix)\(image.base64Data)"
                        contentParts.append([
                            AgentToolTokens.schemaTypeKey: Keys.imageURLPartType,
                            Keys.imageURLKey: [
                                Keys.urlKey: dataURI
                            ]
                        ])
                    }
                    messagesArray.append([
                        AgentToolTokens.wireRoleKey: wireRole,
                        AgentToolTokens.wireContentKey: contentParts
                    ])
                }
            }
        }

        // Инъекция точки останова KV-кеша на последний блок последнего сообщения для моделей Anthropic/Gemini через OpenRouter (Контур #1, SDD AC-1)
        if shouldInjectOpenRouter, !messagesArray.isEmpty {
            let lastIndex = messagesArray.count - 1
            var lastMessage = messagesArray[lastIndex]
            let role = lastMessage[AgentToolTokens.wireRoleKey] as? String
            if role == AgentToolTokens.wireUserRole || role == AgentToolTokens.wireAssistantRole {
                if let text = lastMessage[AgentToolTokens.wireContentKey] as? String, !text.isEmpty {
                    lastMessage[AgentToolTokens.wireContentKey] = [
                        [
                            AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                            AgentCacheTokens.textBlockKey: text,
                            AgentCacheTokens.cacheControlKey: LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                        ]
                    ]
                    messagesArray[lastIndex] = lastMessage
                } else if var parts = lastMessage[AgentToolTokens.wireContentKey] as? [[String: Any]], !parts.isEmpty {
                    let lastPartIndex = parts.count - 1
                    var lastPart = parts[lastPartIndex]
                    lastPart[AgentCacheTokens.cacheControlKey] = LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                    parts[lastPartIndex] = lastPart
                    lastMessage[AgentToolTokens.wireContentKey] = parts
                    messagesArray[lastIndex] = lastMessage
                }
            }
        }

        var body: [String: Any] = [
            AgentToolTokens.wireModelKey: request.model.modelIdentifier,
            AgentToolTokens.wireStreamKey: true,
            Tokens.streamOptionsKey: [Tokens.includeUsageKey: true],
            AgentToolTokens.wireMessagesKey: messagesArray
        ]

        // Маршрутизация на закреплённые GPU-воркеры OpenAI через prompt_cache_key (Контур #1, SDD AC-1)
        if LLMPromptCacheWirePolicy.shouldInjectOpenAIPromptCacheKey(for: request.model, cacheHints: request.cacheHints) {
            body[AgentCacheTokens.promptCacheKeyField] = request.cacheHints?.promptCacheKey
        }

        // Каноническая сортировка инструментов для предотвращения инвалидации байтового префикса (Контур #1, SDD AC-1)
        let sortedTools = LLMPromptCacheWirePolicy.canonicalSortedTools(request.tools)
        if !sortedTools.isEmpty {
            body[AgentToolTokens.wireToolsKey] = sortedTools.map { encodeToolDefinition($0) }
        }

        return try LLMPromptCacheWirePolicy.serializeCanonicalJSON(body)
    }

    private static func encodeToolDefinition(_ definition: AgentToolDefinition) -> [String: Any] {
        [
            AgentToolTokens.schemaTypeKey: Keys.functionType,
            Keys.function: [
                AgentToolTokens.wireNameKey: definition.name,
                AgentToolTokens.schemaDescriptionKey: definition.description,
                Keys.parameters: definition.inputSchemaDictionary
            ]
        ]
    }

    /// Проверяет, относится ли целевая модель к семейству Google Gemini (прямой API или через OpenRouter/шлюз), где обязателен `extra_content.google.thought_signature`.
    public static func isGoogleGeminiModel(_ model: LLMModelDescriptor) -> Bool {
        let providerLower = model.provider.lowercased()
        let idLower = model.modelIdentifier.lowercased()
        return providerLower.contains(AgentToolTokens.geminiKeyword)
            || providerLower.contains(AgentToolTokens.googleKeyword)
            || idLower.contains(AgentToolTokens.geminiKeyword)
            || idLower.contains(AgentToolTokens.googleKeyword)
    }

    /// Извлекает `thought_signature` из словаря `tool_call` или `delta` (`extra_content.google.thought_signature`).
    private static func extractThoughtSignature(
        from rawCall: [String: Any],
        fallbackContainer: [String: Any]? = nil
    ) -> String? {
        for container in [rawCall, fallbackContainer].compactMap({ $0 }) {
            if let extra = container[AgentToolTokens.wireExtraContentKey] as? [String: Any],
               let google = extra[AgentToolTokens.wireGoogleVendorKey] as? [String: Any] {
                if let sig = (google[AgentToolTokens.wireThoughtSignatureSnakeKey] as? String)?.trimmedNonEmpty {
                    return sig
                }
                if let sig = (google[AgentToolTokens.wireThoughtSignatureCamelKey] as? String)?.trimmedNonEmpty {
                    return sig
                }
            }
            if let sig = (container[AgentToolTokens.wireThoughtSignatureSnakeKey] as? String)?.trimmedNonEmpty {
                return sig
            }
            if let sig = (container[AgentToolTokens.wireThoughtSignatureCamelKey] as? String)?.trimmedNonEmpty {
                return sig
            }
        }
        return nil
    }

    // MARK: - Потоковый аккумулятор SSE фрагментов delta.tool_calls

    /// Состояние накопления фрагментированных вызовов инструментов в рамках одного SSE-потока OpenAI (`AC-3`).
    public struct StreamAccumulator: Sendable {
        private struct PartialCall: Sendable {
            var id: String = ""
            var name: String = ""
            var arguments: String = ""
            var thoughtSignature: String?
        }

        private var partialCallsByIndex: [Int: PartialCall] = [:]

        public init() {}

        /// Обрабатывает JSON-объект одной строки `data:` и возвращает готовые текстовые дельты или одиночные вызовы.
        public mutating func consume(json: [String: Any]) -> [LLMStreamEvent] {
            var events: [LLMStreamEvent] = []

            if let usageDict = json[Tokens.usageKey] as? [String: Any] {
                let promptTokens = (usageDict[Tokens.promptTokensKey] as? Int) ?? 0
                let completionTokens = (usageDict[Tokens.completionTokensKey] as? Int) ?? 0

                let promptDetails = usageDict[Tokens.promptTokensDetailsKey] as? [String: Any]
                let cachedFromDetails = promptDetails?[Tokens.cachedTokensKey] as? Int
                let cacheHitTopLevel = usageDict[Tokens.promptCacheHitTokensKey] as? Int
                let cacheRead = cachedFromDetails ?? cacheHitTopLevel ?? 0
                let cacheCreation = (promptDetails?[Tokens.cacheCreationInputTokensKey] as? Int)
                    ?? (usageDict[Tokens.cacheCreationInputTokensKey] as? Int)
                    ?? 0

                let completionDetails = usageDict[Tokens.completionTokensDetailsKey] as? [String: Any]
                let reasoningTokens = (completionDetails?[Tokens.reasoningTokensKey] as? Int) ?? 0

                if promptTokens > 0 || completionTokens > 0 || cacheRead > 0 {
                    events.append(
                        .usage(
                            LLMTokenUsage(
                                inputTokens: promptTokens,
                                outputTokens: completionTokens,
                                cacheReadInputTokens: cacheRead,
                                cacheCreationInputTokens: cacheCreation,
                                reasoningOutputTokens: reasoningTokens
                            )
                        )
                    )
                }
            }

            guard let choices = json[Keys.choices] as? [[String: Any]],
                  let firstChoice = choices.first else {
                return events
            }

            if let delta = firstChoice[AgentToolTokens.wireDeltaKey] as? [String: Any] {
                if let content = delta[AgentToolTokens.wireContentKey] as? String, !content.isEmpty {
                    events.append(.textDelta(content))
                }
                if let toolCalls = delta[Keys.toolCalls] as? [[String: Any]] {
                    for (pos, rawCall) in toolCalls.enumerated() {
                        let idx = (rawCall[AgentToolTokens.wireIndexKey] as? Int) ?? pos
                        var entry = partialCallsByIndex[idx] ?? PartialCall()
                        if let id = rawCall[AgentToolTokens.wireIDKey] as? String, !id.isEmpty {
                            entry.id = id
                        }
                        if let fn = rawCall[Keys.function] as? [String: Any] {
                            if let name = fn[AgentToolTokens.wireNameKey] as? String, !name.isEmpty {
                                entry.name += name
                            }
                            if let args = fn[Keys.arguments] as? String, !args.isEmpty {
                                entry.arguments += args
                            }
                        }
                        if let signature = OpenAIToolWireCodec.extractThoughtSignature(from: rawCall, fallbackContainer: delta) {
                            entry.thoughtSignature = signature
                        }
                        partialCallsByIndex[idx] = entry
                    }
                }
            } else if let message = firstChoice[Keys.message] as? [String: Any] {
                if let content = message[AgentToolTokens.wireContentKey] as? String, !content.isEmpty {
                    events.append(.textDelta(content))
                }
                if let toolCalls = message[Keys.toolCalls] as? [[String: Any]] {
                    for (pos, rawCall) in toolCalls.enumerated() {
                        if let fn = rawCall[Keys.function] as? [String: Any],
                           let name = fn[AgentToolTokens.wireNameKey] as? String, !name.isEmpty {
                            let id = (rawCall[AgentToolTokens.wireIDKey] as? String) ?? "\(Keys.fallbackCallIDPrefix)\(pos)"
                            let args = (fn[Keys.arguments] as? String) ?? AgentToolTokens.emptyJSONObject
                            let signature = OpenAIToolWireCodec.extractThoughtSignature(from: rawCall, fallbackContainer: message)
                            events.append(
                                .toolCall(
                                    AgentToolCall(
                                        id: id,
                                        toolName: name,
                                        argumentsJSON: args,
                                        thoughtSignature: signature
                                    )
                                )
                            )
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
                let resolvedArgs = partial.arguments.isEmpty ? AgentToolTokens.emptyJSONObject : partial.arguments
                result.append(
                    .toolCall(
                        AgentToolCall(
                            id: resolvedID,
                            toolName: partial.name,
                            argumentsJSON: resolvedArgs,
                            thoughtSignature: partial.thoughtSignature
                        )
                    )
                )
            }
            partialCallsByIndex.removeAll()
            return result
        }
    }
}

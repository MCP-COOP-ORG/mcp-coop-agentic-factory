// ABOUTME: EngineRuntime/LLM/OpenAIToolWireCodec.swift
// ROLE: Сериализация запросов с tools/tool_calls и потоковый аккумулятор SSE delta.tool_calls для протокола OpenAI-compatible.
// BOUNDARIES: Запрещены сетевой I/O, обращение к URLSession, UI-слой и неканоническая сериализация словарей.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

package import Domain
package import Foundation

/// Кодек формирования JSON-тела запроса и сборки потоковых `tool_calls` для протокола `.openAICompatible`.
package enum OpenAIToolWireCodec: Sendable {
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

    /// Сериализует `LLMChatRequest` в канонический JSON `Data` для эндпоинта `POST /v1/chat/completions`.
    package static func encodeRequestBody(for request: LLMChatRequest) throws -> Data {
        var messagesArray: [[String: Any]] = []

        let isExplicitBreakpointEnabled = request.cacheHints?.isExplicitBreakpointEnabled ?? true
        let shouldInjectOpenRouter = isExplicitBreakpointEnabled
            && LLMPromptCacheWirePolicy.shouldInjectOpenRouterCacheControl(for: request.model)

        if let trimmedSystem = request.systemPrompt?.trimmedNonEmpty {
            let systemContent: Any = shouldInjectOpenRouter
                ? LLMPromptCacheWirePolicy.makeEphemeralTextBlocks(trimmedSystem)
                : trimmedSystem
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

        if shouldInjectOpenRouter {
            LLMPromptCacheWirePolicy.injectEphemeralBreakpointIntoLastMessage(
                &messagesArray,
                allowedRoles: [AgentToolTokens.wireUserRole, AgentToolTokens.wireAssistantRole]
            )
        }

        var body: [String: Any] = [
            AgentToolTokens.wireModelKey: request.model.modelIdentifier,
            AgentToolTokens.wireStreamKey: true,
            Tokens.streamOptionsKey: [Tokens.includeUsageKey: true],
            AgentToolTokens.wireMessagesKey: messagesArray
        ]

        if LLMPromptCacheWirePolicy.shouldInjectOpenAIPromptCacheKey(
            for: request.model,
            cacheHints: request.cacheHints
        ) {
            body[AgentCacheTokens.promptCacheKeyField] = request.cacheHints?.promptCacheKey
        }

        let sortedTools = LLMPromptCacheWirePolicy.canonicalSortedTools(request.tools)
        if !sortedTools.isEmpty {
            body[AgentToolTokens.wireToolsKey] = sortedTools.map { encodeToolDefinition($0) }
        }

        return try LLMPromptCacheWirePolicy.serializeCanonicalJSON(body)
    }

    /// Проверяет принадлежность модели к семейству Google Gemini, где обязателен
    /// `extra_content.google.thought_signature`.
    package static func isGoogleGeminiModel(_ model: LLMModelDescriptor) -> Bool {
        let providerLower = model.provider.lowercased()
        let idLower = model.modelIdentifier.lowercased()
        return providerLower.contains(AgentToolTokens.geminiKeyword)
            || providerLower.contains(AgentToolTokens.googleKeyword)
            || idLower.contains(AgentToolTokens.geminiKeyword)
            || idLower.contains(AgentToolTokens.googleKeyword)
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

    private static func extractThoughtSignature(
        from rawCall: [String: Any],
        fallbackContainer: [String: Any]? = nil
    ) -> String? {
        for container in [rawCall, fallbackContainer].compactMap(\.self) {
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

    /// Состояние накопления фрагментированных вызовов инструментов в рамках одного SSE-потока OpenAI.
    package struct StreamAccumulator: Sendable {
        private struct PartialCall: Sendable {
            var id: String = ""
            var name: String = ""
            var arguments: String = ""
            var thoughtSignature: String?
        }

        private var partialCallsByIndex: [Int: PartialCall] = [:]

        package init() {}

        /// Обрабатывает JSON-объект одной строки `data:` и возвращает текстовые дельты, метрики расхода или завершённые
        /// вызовы.
        package mutating func consume(json: [String: Any]) -> [LLMStreamEvent] {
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
                        let rawIndex = rawCall[AgentToolTokens.wireIndexKey] as? Int
                        let incomingID = (rawCall[AgentToolTokens.wireIDKey] as? String)?.trimmedNonEmpty
                        let fn = rawCall[Keys.function] as? [String: Any]
                        let incomingName = (fn?[AgentToolTokens.wireNameKey] as? String)?.trimmedNonEmpty
                        let idx = resolveTargetIndex(
                            rawIndex: rawIndex,
                            fallbackPosition: pos,
                            incomingID: incomingID,
                            incomingName: incomingName
                        )
                        var entry = partialCallsByIndex[idx] ?? PartialCall()
                        if let incomingID {
                            entry.id = incomingID
                        }
                        if let fn {
                            if let name = fn[AgentToolTokens.wireNameKey] as? String, !name.isEmpty {
                                entry.name += name
                            }
                            if let args = fn[Keys.arguments] as? String, !args.isEmpty {
                                entry.arguments += args
                            }
                        }
                        if let signature = OpenAIToolWireCodec.extractThoughtSignature(
                            from: rawCall,
                            fallbackContainer: delta
                        ) {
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
                            let id = (rawCall[
                                AgentToolTokens.wireIDKey
                            ] as? String) ?? "\(Keys.fallbackCallIDPrefix)\(pos)"
                            let args = (fn[Keys.arguments] as? String) ?? AgentToolTokens.emptyJSONObject
                            let signature = OpenAIToolWireCodec.extractThoughtSignature(
                                from: rawCall,
                                fallbackContainer: message
                            )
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

        /// Разрешает целевой индекс буфера `partialCallsByIndex`, не склеивая параллельные вызовы Gemini с
        /// одинаковым/отсутствующим `index`.
        private func resolveTargetIndex(
            rawIndex: Int?,
            fallbackPosition: Int,
            incomingID: String?,
            incomingName: String?
        ) -> Int {
            if let incomingID,
               let existingByID = partialCallsByIndex.first(where: { $0.value.id == incomingID })?.key {
                return existingByID
            }

            let candidate = rawIndex ?? fallbackPosition
            guard let existing = partialCallsByIndex[candidate] else {
                return candidate
            }

            let hasDifferentID = incomingID != nil && !existing.id.isEmpty && existing.id != incomingID
            let isUnindexedCompleteCallCollision = rawIndex == nil
                && incomingName != nil
                && !existing.name.isEmpty
                && !existing.arguments.isEmpty

            if hasDifferentID || isUnindexedCompleteCallCollision {
                return (partialCallsByIndex.keys.max() ?? -1) + 1
            }

            return candidate
        }

        /// Финализирует накопленные `tool_calls` в порядке индексов по завершении SSE-потока.
        package mutating func flushFinishedToolCalls() -> [LLMStreamEvent] {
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

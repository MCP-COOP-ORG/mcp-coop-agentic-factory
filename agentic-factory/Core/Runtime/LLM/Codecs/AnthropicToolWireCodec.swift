//
//  AnthropicToolWireCodec.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Кодек сериализации запросов с поддержкой tools / tool_use / tool_result и потокового парсинга SSE input_json_delta для протокола Anthropic Messages (SDD AC-3 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Кодек формирования JSON-тела запроса и сборки потоковых блоков `tool_use` для протокола `.anthropicMessages` (`AC-3`).
nonisolated public enum AnthropicToolWireCodec: Sendable {
    private enum Tokens {
        static let eventMessageStart = "message_start"
        static let eventMessageDelta = "message_delta"
        static let eventMessageStop = "message_stop"
        static let messageKey = "message"
        static let usageKey = "usage"
        static let inputTokensKey = "input_tokens"
        static let outputTokensKey = "output_tokens"
        static let cacheReadInputTokensKey = "cache_read_input_tokens"
        static let cacheCreationInputTokensKey = "cache_creation_input_tokens"
    }

    private enum Keys {
        static let maxTokens = "max_tokens"
        static let system = "system"
        static let input = "input"
        static let inputSchema = "input_schema"
        static let toolUseID = "tool_use_id"
        static let isError = "is_error"
        static let contentBlock = "content_block"
        static let text = "text"
        static let partialJSON = "partial_json"

        static let textType = "text"
        static let imageType = "image"
        static let source = "source"
        static let base64SourceType = "base64"
        static let mediaType = "media_type"
        static let data = "data"
        static let toolUseType = "tool_use"
        static let toolResultType = "tool_result"
        static let contentBlockStartEvent = "content_block_start"
        static let contentBlockDeltaEvent = "content_block_delta"
        static let contentBlockStopEvent = "content_block_stop"
        static let inputJSONDeltaType = "input_json_delta"
        static let fallbackCallIDPrefix = "toolu_"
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
                    AgentToolTokens.schemaTypeKey: Keys.toolResultType,
                    Keys.toolUseID: toolCallID,
                    AgentToolTokens.wireContentKey: msg.content,
                    Keys.isError: msg.isToolError
                ]
                messagesArray.append([
                    AgentToolTokens.wireRoleKey: AgentToolTokens.wireUserRole,
                    AgentToolTokens.wireContentKey: [resultBlock]
                ])
            } else if !msg.toolCalls.isEmpty {
                var blocks: [[String: Any]] = []
                if let text = msg.content.trimmedNonEmpty {
                    blocks.append([
                        AgentToolTokens.schemaTypeKey: Keys.textType,
                        Keys.text: text
                    ])
                }
                for call in msg.toolCalls {
                    let parsedInput = (call.argumentsJSON.data(using: .utf8))
                        .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                    blocks.append([
                        AgentToolTokens.schemaTypeKey: Keys.toolUseType,
                        AgentToolTokens.wireIDKey: call.id,
                        AgentToolTokens.wireNameKey: call.toolName,
                        Keys.input: parsedInput
                    ])
                }
                messagesArray.append([
                    AgentToolTokens.wireRoleKey: AgentToolTokens.wireAssistantRole,
                    AgentToolTokens.wireContentKey: blocks
                ])
            } else {
                let wireRole = (msg.role == .user) ? AgentToolTokens.wireUserRole : AgentToolTokens.wireAssistantRole
                if msg.imageAttachments.isEmpty {
                    messagesArray.append([
                        AgentToolTokens.wireRoleKey: wireRole,
                        AgentToolTokens.wireContentKey: msg.content
                    ])
                } else {
                    var contentBlocks: [[String: Any]] = []
                    for image in msg.imageAttachments {
                        contentBlocks.append([
                            AgentToolTokens.schemaTypeKey: Keys.imageType,
                            Keys.source: [
                                AgentToolTokens.schemaTypeKey: Keys.base64SourceType,
                                Keys.mediaType: image.mimeType,
                                Keys.data: image.base64Data
                            ]
                        ])
                    }
                    if !msg.content.isEmpty {
                        contentBlocks.append([
                            AgentToolTokens.schemaTypeKey: Keys.textType,
                            Keys.text: msg.content
                        ])
                    }
                    messagesArray.append([
                        AgentToolTokens.wireRoleKey: wireRole,
                        AgentToolTokens.wireContentKey: contentBlocks
                    ])
                }
            }
        }

        let isExplicitBreakpointEnabled = request.cacheHints?.isExplicitBreakpointEnabled ?? true

        // Инъекция точки останова KV-кеша на последний блок последнего сообщения диалога (Контур #1, SDD AC-1)
        if isExplicitBreakpointEnabled, !messagesArray.isEmpty {
            let lastIndex = messagesArray.count - 1
            var lastMessage = messagesArray[lastIndex]
            if let text = lastMessage[AgentToolTokens.wireContentKey] as? String, !text.isEmpty {
                lastMessage[AgentToolTokens.wireContentKey] = [
                    [
                        AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                        AgentCacheTokens.textBlockKey: text,
                        AgentCacheTokens.cacheControlKey: LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                    ]
                ]
                messagesArray[lastIndex] = lastMessage
            } else if var contentBlocks = lastMessage[AgentToolTokens.wireContentKey] as? [[String: Any]], !contentBlocks.isEmpty {
                let lastBlockIndex = contentBlocks.count - 1
                var lastBlock = contentBlocks[lastBlockIndex]
                lastBlock[AgentCacheTokens.cacheControlKey] = LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                contentBlocks[lastBlockIndex] = lastBlock
                lastMessage[AgentToolTokens.wireContentKey] = contentBlocks
                messagesArray[lastIndex] = lastMessage
            }
        }

        var body: [String: Any] = [
            AgentToolTokens.wireModelKey: request.model.modelIdentifier,
            Keys.maxTokens: maxTokens,
            AgentToolTokens.wireStreamKey: true,
            AgentToolTokens.wireMessagesKey: messagesArray
        ]

        // Инъекция точки останова KV-кеша на системный промпт при включённом кешировании (Контур #1, SDD AC-1)
        if let trimmedSystem = request.systemPrompt?.trimmedNonEmpty {
            if isExplicitBreakpointEnabled {
                body[Keys.system] = [
                    [
                        AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                        AgentCacheTokens.textBlockKey: trimmedSystem,
                        AgentCacheTokens.cacheControlKey: LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                    ]
                ]
            } else {
                body[Keys.system] = trimmedSystem
            }
        }

        // Каноническая сортировка инструментов и инъекция точки останова KV-кеша на последний инструмент (Контур #1, SDD AC-1)
        let sortedTools = LLMPromptCacheWirePolicy.canonicalSortedTools(request.tools)
        if !sortedTools.isEmpty {
            var toolsPayload = sortedTools.map { encodeToolDefinition($0) }
            if isExplicitBreakpointEnabled, !toolsPayload.isEmpty {
                let lastToolIndex = toolsPayload.count - 1
                var lastTool = toolsPayload[lastToolIndex]
                lastTool[AgentCacheTokens.cacheControlKey] = LLMPromptCacheWirePolicy.ephemeralCacheControlBlock
                toolsPayload[lastToolIndex] = lastTool
            }
            body[AgentToolTokens.wireToolsKey] = toolsPayload
        }

        return try LLMPromptCacheWirePolicy.serializeCanonicalJSON(body)
    }

    private static func encodeToolDefinition(_ definition: AgentToolDefinition) -> [String: Any] {
        [
            AgentToolTokens.wireNameKey: definition.name,
            AgentToolTokens.schemaDescriptionKey: definition.description,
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
        private var uncachedInputTokens: Int = 0
        private var cacheReadInputTokens: Int = 0
        private var cacheCreationInputTokens: Int = 0
        private var outputTokens: Int = 0
        private var hasUsageData: Bool = false
        private var didEmitUsage: Bool = false

        public init() {}

        /// Обрабатывает JSON-объект одной строки `data:` протокола Anthropic SSE.
        public mutating func consume(json: [String: Any]) -> [LLMStreamEvent] {
            let eventType = (json[AgentToolTokens.schemaTypeKey] as? String) ?? ""
            let blockIndex = (json[AgentToolTokens.wireIndexKey] as? Int) ?? 0

            switch eventType {
            case Tokens.eventMessageStart:
                let messageDict = json[Tokens.messageKey] as? [String: Any]
                if let usageDict = (messageDict?[Tokens.usageKey] as? [String: Any]) ?? (json[Tokens.usageKey] as? [String: Any]) {
                    absorbUsageDictionary(usageDict)
                }
                return []

            case Tokens.eventMessageDelta:
                if let usageDict = json[Tokens.usageKey] as? [String: Any] {
                    absorbUsageDictionary(usageDict)
                }
                return []

            case Tokens.eventMessageStop:
                if let usageEvent = takePendingUsageEventIfNeeded() {
                    return [usageEvent]
                }
                return []

            case Keys.contentBlockStartEvent:
                if let block = json[Keys.contentBlock] as? [String: Any],
                   let blockType = block[AgentToolTokens.schemaTypeKey] as? String,
                   blockType == Keys.toolUseType,
                   let name = block[AgentToolTokens.wireNameKey] as? String {
                    let id = (block[AgentToolTokens.wireIDKey] as? String) ?? "\(Keys.fallbackCallIDPrefix)\(blockIndex)"
                    var initialJSON = ""
                    if let inputDict = block[Keys.input] as? [String: Any], !inputDict.isEmpty,
                       let data = try? LLMPromptCacheWirePolicy.serializeCanonicalJSON(inputDict),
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
                guard let delta = json[AgentToolTokens.wireDeltaKey] as? [String: Any] else { return [] }
                if let text = delta[Keys.text] as? String, !text.isEmpty {
                    return [.textDelta(text)]
                }
                if let deltaType = delta[AgentToolTokens.schemaTypeKey] as? String,
                   deltaType == Keys.inputJSONDeltaType,
                   let partial = delta[Keys.partialJSON] as? String {
                    activeToolBlocksByIndex[blockIndex]?.argumentsJSON += partial
                }
                return []

            case Keys.contentBlockStopEvent:
                guard let finished = activeToolBlocksByIndex.removeValue(forKey: blockIndex) else {
                    return []
                }
                let resolvedArgs = finished.argumentsJSON.isEmpty ? AgentToolTokens.emptyJSONObject : finished.argumentsJSON
                return [.toolCall(AgentToolCall(id: finished.id, toolName: finished.name, argumentsJSON: resolvedArgs))]

            default:
                if let delta = json[AgentToolTokens.wireDeltaKey] as? [String: Any],
                   let text = delta[Keys.text] as? String, !text.isEmpty {
                    return [.textDelta(text)]
                }
                return []
            }
        }

        /// Финализирует незакрытые блоки `tool_use`, если поток завершился без `content_block_stop`.
        public mutating func flushFinishedToolCalls() -> [LLMStreamEvent] {
            var events: [LLMStreamEvent] = []
            if !activeToolBlocksByIndex.isEmpty {
                let sortedIndices = activeToolBlocksByIndex.keys.sorted()
                for idx in sortedIndices {
                    guard let block = activeToolBlocksByIndex[idx] else { continue }
                    let resolvedArgs = block.argumentsJSON.isEmpty ? AgentToolTokens.emptyJSONObject : block.argumentsJSON
                    events.append(.toolCall(AgentToolCall(id: block.id, toolName: block.name, argumentsJSON: resolvedArgs)))
                }
                activeToolBlocksByIndex.removeAll()
            }
            if let usageEvent = takePendingUsageEventIfNeeded() {
                events.append(usageEvent)
            }
            return events
        }

        private mutating func absorbUsageDictionary(_ usageDict: [String: Any]) {
            if let input = usageDict[Tokens.inputTokensKey] as? Int { uncachedInputTokens = input }
            if let cacheRead = usageDict[Tokens.cacheReadInputTokensKey] as? Int { cacheReadInputTokens = cacheRead }
            if let cacheCreation = usageDict[Tokens.cacheCreationInputTokensKey] as? Int { cacheCreationInputTokens = cacheCreation }
            if let output = usageDict[Tokens.outputTokensKey] as? Int { outputTokens = output }
            hasUsageData = true
        }

        private mutating func takePendingUsageEventIfNeeded() -> LLMStreamEvent? {
            guard hasUsageData, !didEmitUsage else { return nil }
            didEmitUsage = true
            let totalInputTokens = uncachedInputTokens + cacheReadInputTokens + cacheCreationInputTokens
            return .usage(
                LLMTokenUsage(
                    inputTokens: totalInputTokens,
                    outputTokens: outputTokens,
                    cacheReadInputTokens: cacheReadInputTokens,
                    cacheCreationInputTokens: cacheCreationInputTokens,
                    reasoningOutputTokens: 0
                )
            )
        }
    }
}

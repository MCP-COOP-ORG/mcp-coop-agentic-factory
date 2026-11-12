//
//  LLMPromptCacheWirePolicy.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Политика канонической сериализации префикса промптов, детерминированного формирования ключей кеширования и инъекции точек останова KV-кеша Контура #1 (SDD con-runtime-agent-caching AC-1, AC-2 / SRP / Zero Magic / Sendable)
//

import CryptoKit
import Foundation

// MARK: - AC-1: Канонические семейства эндпоинтов провайдеров LLM

/// Канонические семейства провайдеров LLM для политик префиксного кеширования и конфигурации сетевых эндпоинтов (`AC-1`).
nonisolated public enum LLMProviderEndpointKind: String, Sendable, Equatable, Hashable, CaseIterable {
    case openRouter = "openrouter"
    case openAI = "openai"
    case anthropic = "anthropic"
    case googleGemini = "google gemini"
    case deepSeek = "deepseek"
    case custom = "custom"

    private enum Tokens {
        static let openRouter = "openrouter"
        static let openAI = "openai"
        static let anthropic = "anthropic"
        static let deepSeek = "deepseek"
        static let gemini = "gemini"
        static let google = "google"
    }

    /// Разрешает семейство провайдера из произвольной строки названия или прямого URL эндпоинта.
    public static func resolve(from provider: String) -> LLMProviderEndpointKind {
        let normalized = provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.contains(Tokens.openRouter) {
            return .openRouter
        }
        if normalized.contains(Tokens.openAI) {
            return .openAI
        }
        if normalized.contains(Tokens.anthropic) {
            return .anthropic
        }
        if normalized.contains(Tokens.deepSeek) {
            return .deepSeek
        }
        if normalized.contains(Tokens.gemini) || normalized.contains(Tokens.google) {
            return .googleGemini
        }
        return .custom
    }
}

// MARK: - AC-1, AC-2: Политика префиксного кеширования Контура #1

/// Политика канонической сериализации префикса промптов, вычисления криптографических хешей и инъекции точек останова KV-кеша (`AC-1`, `AC-2`).
nonisolated public struct LLMPromptCacheWirePolicy: Sendable {
    private enum Tokens {
        static let hexByteFormat = "%02x"
    }

    public init() {}

    /// Вычисляет полный 64-символьный шестнадцатеричный `SHA-256` хеш переданной строки в нижнем регистре (`AC-1`).
    public static func sha256Hex(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: Tokens.hexByteFormat, $0) }.joined()
    }

    /// Возвращает короткий префикс `SHA-256` хеша длиной `AgentCacheTokens.shortHashPrefixLength` символов для паспортов и логов (`AC-1`, `AC-2`).
    public static func shortSHA256Hex(_ text: String) -> String {
        String(sha256Hex(text).prefix(AgentCacheTokens.shortHashPrefixLength))
    }

    /// Формирует детерминированный ключ кеша промпта (`prompt_cache_key`) для OpenAI на основе сессии, роли агента и когнитивного модуля (`AC-1`).
    public static func makePromptCacheKey(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind
    ) -> String {
        let composite = "\(sessionID.uuidString)\(AgentCacheTokens.keySeparator)\(actorTag.code)\(AgentCacheTokens.keySeparator)\(moduleKind.rawValue)"
        return sha256Hex(composite)
    }

    /// Сортирует список определений инструментов в каноническом лексикографическом порядке по имени (`lhs.name < rhs.name`) для стабильности байтового префикса KV-кеша (`AC-1`).
    public static func canonicalSortedTools(_ tools: [AgentToolDefinition]) -> [AgentToolDefinition] {
        tools.sorted { $0.name < $1.name }
    }

    /// Вычисляет детерминированную `SHA-256` сигнатуру отсортированных определений инструментов с учётом вложенной JSON Schema (`AC-1`, `AC-2`, `con-runtime-decisions-api AC-3`).
    public static func makeToolsSignatureHash(_ tools: [AgentToolDefinition]) -> String {
        let sortedTools = canonicalSortedTools(tools)
        var composite = ""
        for tool in sortedTools {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(tool.name)
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(tool.description)
            for prop in tool.properties.sorted(by: { $0.name < $1.name }) {
                appendPropertySignature(prop, into: &composite)
            }
            for req in tool.requiredParameters.sorted() {
                composite.append(AgentCacheTokens.keySeparator)
                composite.append(req)
            }
        }
        return sha256Hex(composite)
    }

    private static func appendPropertySignature(
        _ prop: AgentToolParameterProperty,
        into composite: inout String
    ) {
        composite.append(AgentCacheTokens.keySeparator)
        composite.append(prop.name)
        composite.append(AgentCacheTokens.keySeparator)
        composite.append(prop.type)
        composite.append(AgentCacheTokens.keySeparator)
        composite.append(prop.description)
        if let enumValues = prop.enumValues, !enumValues.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaEnumKey)
            for value in enumValues {
                composite.append(AgentCacheTokens.keySeparator)
                composite.append(value)
            }
        }
        if let items = prop.items {
            appendItemsSignature(items, into: &composite)
        }
        if let nestedProperties = prop.properties, !nestedProperties.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaPropertiesKey)
            for child in nestedProperties.sorted(by: { $0.name < $1.name }) {
                appendPropertySignature(child, into: &composite)
            }
        }
        if let nestedRequired = prop.requiredParameters, !nestedRequired.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaRequiredKey)
            for req in nestedRequired.sorted() {
                composite.append(AgentCacheTokens.keySeparator)
                composite.append(req)
            }
        }
    }

    private static func appendItemsSignature(
        _ items: AgentToolSchemaItems,
        into composite: inout String
    ) {
        composite.append(AgentCacheTokens.keySeparator)
        composite.append(AgentToolTokens.schemaItemsKey)
        composite.append(AgentCacheTokens.keySeparator)
        composite.append(items.type)
        if let description = items.description, !description.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(description)
        }
        if let enumValues = items.enumValues, !enumValues.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaEnumKey)
            for value in enumValues {
                composite.append(AgentCacheTokens.keySeparator)
                composite.append(value)
            }
        }
        if let nestedItems = items.items {
            appendItemsSignature(nestedItems, into: &composite)
        }
        if let nestedProperties = items.properties, !nestedProperties.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaPropertiesKey)
            for child in nestedProperties.sorted(by: { $0.name < $1.name }) {
                appendPropertySignature(child, into: &composite)
            }
        }
        if let nestedRequired = items.requiredParameters, !nestedRequired.isEmpty {
            composite.append(AgentCacheTokens.keySeparator)
            composite.append(AgentToolTokens.schemaRequiredKey)
            for req in nestedRequired.sorted() {
                composite.append(AgentCacheTokens.keySeparator)
                composite.append(req)
            }
        }
    }

    /// Вычисляет компактный сигнатурный хеш неизменной шапки промпта (`systemPrompt + sorted tools`) для аудита инвалидации префикса в телеметрии (`AC-1`, `AC-2`).
    public static func makePrefixSignatureHash(
        systemPrompt: String?,
        tools: [AgentToolDefinition]
    ) -> String {
        let toolsSignature = makeToolsSignatureHash(tools)
        return makePrefixSignatureHash(systemPrompt: systemPrompt, toolsSignatureHash: toolsSignature)
    }

    /// Вычисляет компактный сигнатурный хеш неизменной шапки промпта из готовой сигнатуры инструментов (`100% DRY`).
    public static func makePrefixSignatureHash(
        systemPrompt: String?,
        toolsSignatureHash: String
    ) -> String {
        let composite = "\(systemPrompt ?? "")\(AgentCacheTokens.keySeparator)\(toolsSignatureHash)"
        return shortSHA256Hex(composite)
    }

    /// Собирает структуру хинтов кеширования промпта для передачи в `LLMChatRequest` (`AC-1`, `AC-2`).
    public static func makeCacheHints(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        systemPrompt: String?,
        tools: [AgentToolDefinition],
        isExplicitBreakpointEnabled: Bool = true
    ) -> LLMPromptCacheHints {
        let promptCacheKey = makePromptCacheKey(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: moduleKind
        )
        let prefixSignatureHash = makePrefixSignatureHash(
            systemPrompt: systemPrompt,
            tools: tools
        )
        return LLMPromptCacheHints(
            promptCacheKey: promptCacheKey,
            prefixSignatureHash: prefixSignatureHash,
            isExplicitBreakpointEnabled: isExplicitBreakpointEnabled
        )
    }

    /// Словарь блока управления эфемерным кешем Anthropic / OpenRouter: `["type": "ephemeral"]` (`AC-1`).
    public static var ephemeralCacheControlBlock: [String: String] {
        [AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.cacheControlEphemeralValue]
    }

    /// Оборачивает текстовую строку в массив из одного контент-блока с маркером `cache_control: {"type": "ephemeral"}` (`100% DRY` между Anthropic и OpenRouter).
    public static func makeEphemeralTextBlocks(_ text: String) -> [[String: Any]] {
        [
            [
                AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                AgentCacheTokens.textBlockKey: text,
                AgentCacheTokens.cacheControlKey: ephemeralCacheControlBlock
            ]
        ]
    }

    /// Добавляет точку останова `cache_control: {"type": "ephemeral"}` на последний блок последнего сообщения диалога (`100% DRY` между Anthropic и OpenRouter).
    public static func injectEphemeralBreakpointIntoLastMessage(
        _ messagesArray: inout [[String: Any]],
        allowedRoles: Set<String>? = nil
    ) {
        guard !messagesArray.isEmpty else { return }
        let lastIndex = messagesArray.count - 1
        var lastMessage = messagesArray[lastIndex]
        if let allowedRoles {
            guard let role = lastMessage[AgentToolTokens.wireRoleKey] as? String,
                  allowedRoles.contains(role) else {
                return
            }
        }
        if let text = lastMessage[AgentToolTokens.wireContentKey] as? String, !text.isEmpty {
            lastMessage[AgentToolTokens.wireContentKey] = makeEphemeralTextBlocks(text)
            messagesArray[lastIndex] = lastMessage
        } else if var contentBlocks = lastMessage[AgentToolTokens.wireContentKey] as? [[String: Any]], !contentBlocks.isEmpty {
            let lastBlockIndex = contentBlocks.count - 1
            var lastBlock = contentBlocks[lastBlockIndex]
            lastBlock[AgentCacheTokens.cacheControlKey] = ephemeralCacheControlBlock
            contentBlocks[lastBlockIndex] = lastBlock
            lastMessage[AgentToolTokens.wireContentKey] = contentBlocks
            messagesArray[lastIndex] = lastMessage
        }
    }

    /// Определяет, требуется ли внедрять корневое поле `prompt_cache_key` для прямого API OpenAI (`AC-1`).
    public static func shouldInjectOpenAIPromptCacheKey(
        for model: LLMModelDescriptor,
        cacheHints: LLMPromptCacheHints?
    ) -> Bool {
        LLMProviderEndpointKind.resolve(from: model.provider) == .openAI
            && !(cacheHints?.promptCacheKey.isEmpty ?? true)
    }

    /// Определяет, требуется ли внедрять маркеры `cache_control` для шлюза OpenRouter с моделями Anthropic или Google Gemini (`AC-1`).
    public static func shouldInjectOpenRouterCacheControl(for model: LLMModelDescriptor) -> Bool {
        guard LLMProviderEndpointKind.resolve(from: model.provider) == .openRouter else {
            return false
        }
        let lowercasedID = model.modelIdentifier.lowercased()
        return lowercasedID.contains(AgentCacheTokens.openRouterAnthropicPrefix)
            || lowercasedID.contains(AgentCacheTokens.openRouterClaudeSubstring)
            || lowercasedID.contains(AgentCacheTokens.openRouterGooglePrefix)
            || lowercasedID.contains(AgentCacheTokens.openRouterGeminiSubstring)
    }

    /// Сериализует JSON-объект с гарантированной лексикографической сортировкой ключей (`.sortedKeys`) для предотвращения мутаций префикса из-за рандомизации хешей Swift `Dictionary` (`AC-1`).
    public static func serializeCanonicalJSON(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}

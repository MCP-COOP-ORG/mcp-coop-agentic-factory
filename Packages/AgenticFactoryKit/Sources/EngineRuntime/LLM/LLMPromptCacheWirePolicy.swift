// ABOUTME: EngineRuntime/LLM/LLMPromptCacheWirePolicy.swift
// ROLE: Каноническая сериализация префикса промптов, SHA-256 ключи и инъекция точек останова серверного KV-кеша Контура #1.
// BOUNDARIES: Чистый nonisolated-слой политик; запрещены сетевой I/O, SwiftUI, AppStrings и дублирование криптографии поверх CommonFoundation.
// CONTEXT: Используется AnthropicToolWireCodec, OpenAIToolWireCodec и BranchPromptCacheCoordinator для детерминированного кеширования префиксов у провайдеров LLM.

package import Domain
package import Foundation
import CommonFoundation

/// Канонические семейства эндпоинтов провайдеров LLM для политик префиксного кеширования.
package enum LLMProviderEndpointKind: String, Sendable, Equatable, Hashable, CaseIterable {
    case openRouter = "openrouter"
    case openAI = "openai"
    case anthropic
    case googleGemini = "google gemini"
    case deepSeek = "deepseek"
    case custom

    private enum Tokens {
        static let openRouter = "openrouter"
        static let openAI = "openai"
        static let anthropic = "anthropic"
        static let deepSeek = "deepseek"
        static let gemini = "gemini"
        static let google = "google"
    }

    /// Разрешает семейство провайдера из названия или прямого URL эндпоинта.
    package static func resolve(from provider: String) -> LLMProviderEndpointKind {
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

/// Политика канонической сериализации префикса промптов, вычисления дайджестов через `SHA256Digest` и инъекции точек
/// останова KV-кеша.
package struct LLMPromptCacheWirePolicy: Sendable {
    package init() {}

    /// Вычисляет полный 64-символьный шестнадцатеричный `SHA-256` дайджест строки в нижнем регистре через
    /// `CommonFoundation`.
    package static func sha256Hex(_ text: String) -> String {
        SHA256Digest.hex(for: text)
    }

    /// Возвращает короткий префикс `SHA-256` длиной `AgentCacheTokens.shortHashPrefixLength` символов для паспортов и
    /// телеметрии.
    package static func shortSHA256Hex(_ text: String) -> String {
        SHA256Digest.shortHex(for: text, length: AgentCacheTokens.shortHashPrefixLength)
    }

    /// Формирует детерминированный `prompt_cache_key` для маршрутизации на закреплённые GPU-воркеры OpenAI.
    package static func makePromptCacheKey(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind
    ) -> String {
        let sep = AgentCacheTokens.keySeparator
        let composite = "\(sessionID.uuidString)\(sep)\(actorTag.code)\(sep)\(moduleKind.rawValue)"
        return sha256Hex(composite)
    }

    /// Сортирует определения инструментов лексикографически по имени для стабильности байтового префикса KV-кеша.
    package static func canonicalSortedTools(_ tools: [AgentToolDefinition]) -> [AgentToolDefinition] {
        tools.sorted { $0.name < $1.name }
    }

    /// Вычисляет детерминированную `SHA-256` сигнатуру отсортированных инструментов с учётом рекурсивной JSON Schema.
    package static func makeToolsSignatureHash(_ tools: [AgentToolDefinition]) -> String {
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

    /// Вычисляет короткий сигнатурный хеш неизменной шапки промпта (`systemPrompt + sorted tools`).
    package static func makePrefixSignatureHash(
        systemPrompt: String?,
        tools: [AgentToolDefinition]
    ) -> String {
        let toolsSignature = makeToolsSignatureHash(tools)
        return makePrefixSignatureHash(systemPrompt: systemPrompt, toolsSignatureHash: toolsSignature)
    }

    /// Вычисляет короткий сигнатурный хеш шапки промпта из готовой сигнатуры инструментов.
    package static func makePrefixSignatureHash(
        systemPrompt: String?,
        toolsSignatureHash: String
    ) -> String {
        let composite = "\(systemPrompt ?? "")\(AgentCacheTokens.keySeparator)\(toolsSignatureHash)"
        return shortSHA256Hex(composite)
    }

    /// Собирает хинты кеширования промпта для `LLMChatRequest`.
    package static func makeCacheHints(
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

    /// Словарь блока управления эфемерным кешем Anthropic / OpenRouter (`{"type": "ephemeral"}`).
    package static var ephemeralCacheControlBlock: [String: String] {
        [AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.cacheControlEphemeralValue]
    }

    /// Оборачивает строку в массив из одного текстового контент-блока с маркером `cache_control: {"type":
    /// "ephemeral"}`.
    package static func makeEphemeralTextBlocks(_ text: String) -> [[String: Any]] {
        [
            [
                AgentCacheTokens.cacheControlTypeKey: AgentCacheTokens.textBlockTypeValue,
                AgentCacheTokens.textBlockKey: text,
                AgentCacheTokens.cacheControlKey: ephemeralCacheControlBlock
            ]
        ]
    }

    /// Инжектирует точку останова `cache_control: {"type": "ephemeral"}` в последний блок последнего сообщения диалога.
    package static func injectEphemeralBreakpointIntoLastMessage(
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
        } else if var contentBlocks = lastMessage[AgentToolTokens.wireContentKey] as? [[String: Any]],
                  !contentBlocks.isEmpty {
            let lastBlockIndex = contentBlocks.count - 1
            var lastBlock = contentBlocks[lastBlockIndex]
            lastBlock[AgentCacheTokens.cacheControlKey] = ephemeralCacheControlBlock
            contentBlocks[lastBlockIndex] = lastBlock
            lastMessage[AgentToolTokens.wireContentKey] = contentBlocks
            messagesArray[lastIndex] = lastMessage
        }
    }

    /// Проверяет необходимость корневого поля `prompt_cache_key` для прямого API OpenAI.
    package static func shouldInjectOpenAIPromptCacheKey(
        for model: LLMModelDescriptor,
        cacheHints: LLMPromptCacheHints?
    ) -> Bool {
        LLMProviderEndpointKind.resolve(from: model.provider) == .openAI
            && !(cacheHints?.promptCacheKey.isEmpty ?? true)
    }

    /// Проверяет необходимость маркеров `cache_control` для шлюза OpenRouter с моделями Anthropic или Google Gemini.
    package static func shouldInjectOpenRouterCacheControl(for model: LLMModelDescriptor) -> Bool {
        guard LLMProviderEndpointKind.resolve(from: model.provider) == .openRouter else {
            return false
        }
        let lowercasedID = model.modelIdentifier.lowercased()
        return lowercasedID.contains(AgentCacheTokens.openRouterAnthropicPrefix)
            || lowercasedID.contains(AgentCacheTokens.openRouterClaudeSubstring)
            || lowercasedID.contains(AgentCacheTokens.openRouterGooglePrefix)
            || lowercasedID.contains(AgentCacheTokens.openRouterGeminiSubstring)
    }

    /// Сериализует JSON-объект с гарантированной сортировкой ключей (`.sortedKeys`) для детерминизма байтового
    /// префикса.
    package static func serializeCanonicalJSON(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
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
}

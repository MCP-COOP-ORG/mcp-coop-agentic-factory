//
//  LLMModelDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели когнитивных модулей ([THK], [DEC], [EXC]), каталога моделей, провайдеров, протоколов взаимодействия, цепочек фолбэка и ошибок рантайма (SDD AC-1..AC-9 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - AC-1: Когнитивные модули пайплайна агента ([THK], [DEC], [EXC]) и режим инжиниринга (Loop vs Graph)

/// Режим исполнения когнитивного пайплайна агента (`SDD AC-9`):
/// - `.loop` (`Loop Engineering`): классический линейный цикл `ReAct` (`AgentReActLoopRunner`).
/// - `.graph` (`Graph Engineering`): управляемый когнитивный граф состояний `[THK] ⇄ [DEC] → [EXC]` с 3 изолированными ветками памяти (`AgentCognitiveGraphRunner`).
nonisolated public enum AgentEngineeringMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case loop = "loop"
    case graph = "graph"

    public var id: String { rawValue }
}

/// Тип когнитивного модуля в контуре пайплайна агента:
/// - `[THK]` (Thinking / Мышление): обязательный закреплённый модуль (`.pinnedLocked`), генерирующий живые ответы агента в чат.
/// - `[DEC]` (Decision / Решения): конфигурируемый модуль (`.configurable(isPinned: false)`) для высокоуровневых решений и планов.
/// - `[EXC]` (Execution / Исполнение): конфигурируемый модуль (`.configurable(isPinned: false)`) для генерации кода и исполнения инструментов.
nonisolated public enum AgentModelModuleKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case thinking = "THK"
    case decision = "DEC"
    case execution = "EXC"

    public var id: String { rawValue }

    private static let tileIDInfix = "_pipeline_model_"

    /// Код модуля в квадратных скобках для UI-плитки (`[THK]`, `[DEC]`, `[EXC]`).
    public var bracketedBadge: String {
        InfoTileSyntaxTokens.formatBracketedCode(rawValue)
    }

    /// Режим закрепления плитки модуля по умолчанию:
    /// `[THK]` всегда заблокирован наверху списка (`.pinnedLocked`), `[DEC]` и `[EXC]` имеют настраиваемую булавку.
    public var defaultPinMode: InfoTilePinMode {
        switch self {
        case .thinking:
            return .pinnedLocked
        case .decision, .execution:
            return .configurable(isPinned: false)
        }
    }

    /// Генерирует детерминированный ID плитки модуля для конкретного агента (`"MA_pipeline_model_thk"`).
    public func tileID(for actorTag: AgentActorTag) -> String {
        "\(actorTag.code)\(Self.tileIDInfix)\(rawValue.lowercased())"
    }

    /// Восстанавливает тип когнитивного модуля по ID плитки (например, `"MA_pipeline_model_thk"` -> `.thinking`).
    public static func moduleKind(fromTileID tileID: String) -> AgentModelModuleKind? {
        let normalizedID = tileID.lowercased()
        for kind in allCases {
            let suffix = "\(tileIDInfix)\(kind.rawValue.lowercased())"
            if normalizedID.hasSuffix(suffix) {
                return kind
            }
        }
        return nil
    }
}

// MARK: - AC-3: Пресеты популярных провайдеров LLM (Top-5 Autosuggest)

/// Пресеты популярных провайдеров LLM для панели автодополнения и быстрой настройки.
nonisolated public enum LLMProviderPreset: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case openRouter = "OpenRouter"
    case openAI = "OpenAI"
    case anthropic = "Anthropic"
    case googleGemini = "Google Gemini"
    case deepSeek = "DeepSeek"

    public var id: String { rawValue }
}

// MARK: - AC-5: Сетевые протоколы взаимодействия с LLM (Wire Protocols)

/// Протокол сетевого обмена с эндпоинтом LLM:
/// - `.openAICompatible`: эндпоинты `POST /chat/completions` со схемой `stream: true` и форматом SSE `data: {"choices":[{"delta":{"content":"..."}}]}`.
/// - `.anthropicMessages`: эндпоинты `POST /messages` со схемой `stream: true` и форматом SSE `event: content_block_delta`.
nonisolated public enum LLMWireProtocolKind: String, Sendable, Equatable, Hashable, Codable {
    case openAICompatible
    case anthropicMessages
}

// MARK: - AC-5: Резолвер канонических эндпоинтов и сетевых протоколов (OCP / DRY / Zero Magic)

/// Утилита разрешения URL-эндпоинта и протокола обмена по названию провайдера или прямому URL.
nonisolated public enum LLMProviderEndpointResolver: Sendable {
    public static let openRouterChatCompletionsURLString = "https://openrouter.ai/api/v1/chat/completions"
    public static let openAIChatCompletionsURLString = "https://api.openai.com/v1/chat/completions"
    public static let anthropicMessagesURLString = "https://api.anthropic.com/v1/messages"
    public static let googleGeminiOpenAICompatibleURLString = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
    public static let deepSeekChatCompletionsURLString = "https://api.deepseek.com/v1/chat/completions"
    public static let groqChatCompletionsURLString = "https://api.groq.com/openai/v1/chat/completions"
    public static let mistralChatCompletionsURLString = "https://api.mistral.ai/v1/chat/completions"

    private enum Tokens {
        static let httpSchemePrefix = "http://"
        static let httpsSchemePrefix = "https://"
        static let rootPath = "/"
        static let defaultChatCompletionsPath = "/v1/chat/completions"
        static let anthropicMessagesPath = "/v1/messages"
        static let anthropicKeyword = "anthropic"

        static let openRouterKey = "openrouter"
        static let openAIKey = "openai"
        static let anthropicKey = "anthropic"
        static let googleGeminiKey = "google gemini"
        static let geminiAliasKey = "gemini"
        static let googleAliasKey = "google"
        static let deepSeekKey = "deepseek"
        static let groqKey = "groq"
        static let mistralKey = "mistral"
    }

    private static let canonicalEndpointsByAlias: [String: (urlString: String, wireProtocol: LLMWireProtocolKind)] = [
        Tokens.openRouterKey: (openRouterChatCompletionsURLString, .openAICompatible),
        Tokens.openAIKey: (openAIChatCompletionsURLString, .openAICompatible),
        Tokens.anthropicKey: (anthropicMessagesURLString, .anthropicMessages),
        Tokens.googleGeminiKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.geminiAliasKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.googleAliasKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.deepSeekKey: (deepSeekChatCompletionsURLString, .openAICompatible),
        Tokens.groqKey: (groqChatCompletionsURLString, .openAICompatible),
        Tokens.mistralKey: (mistralChatCompletionsURLString, .openAICompatible)
    ]

    /// Разрешает эндпоинт и протокол по имени провайдера или прямому HTTP(S) URL.
    public static func resolve(provider: String) throws(LLMRuntimeError) -> (endpointURL: URL, wireProtocol: LLMWireProtocolKind) {
        guard let trimmed = provider.trimmedNonEmpty else {
            throw .invalidEndpoint(provider: provider)
        }

        let lowercased = trimmed.lowercased()

        // Прямой ввод кастомного URL (например, Ollama, vLLM, локальный прокси или кастомный gateway)
        if lowercased.hasPrefix(Tokens.httpSchemePrefix) || lowercased.hasPrefix(Tokens.httpsSchemePrefix) {
            guard var components = URLComponents(string: trimmed), let host = components.host, !host.isEmpty else {
                throw .invalidEndpoint(provider: provider)
            }
            let isAnthropic = host.contains(Tokens.anthropicKeyword) || components.path.contains(Tokens.anthropicKeyword)
            if components.path.isEmpty || components.path == Tokens.rootPath {
                components.path = isAnthropic ? Tokens.anthropicMessagesPath : Tokens.defaultChatCompletionsPath
            }
            guard let resolvedURL = components.url else {
                throw .invalidEndpoint(provider: provider)
            }
            let protocolKind: LLMWireProtocolKind = isAnthropic ? .anthropicMessages : .openAICompatible
            return (endpointURL: resolvedURL, wireProtocol: protocolKind)
        }

        // Декларативное сопоставление по таблице канонических провайдеров (с фолбэком на шлюз OpenRouter)
        let descriptor = canonicalEndpointsByAlias[lowercased]
            ?? (urlString: openRouterChatCompletionsURLString, wireProtocol: .openAICompatible)
        return try makeEndpoint(
            urlString: descriptor.urlString,
            wireProtocol: descriptor.wireProtocol,
            provider: provider
        )
    }

    private static func makeEndpoint(
        urlString: String,
        wireProtocol: LLMWireProtocolKind,
        provider: String
    ) throws(LLMRuntimeError) -> (endpointURL: URL, wireProtocol: LLMWireProtocolKind) {
        guard let url = URL(string: urlString) else {
            throw .invalidEndpoint(provider: provider)
        }
        return (endpointURL: url, wireProtocol: wireProtocol)
    }
}

// MARK: - AC-2: Дескриптор модели LLM (LLMModelDescriptor)

/// Паспорт подключённой пользователем модели LLM.
nonisolated public struct LLMModelDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public var title: String
    public var provider: String
    public var modelIdentifier: String
    public var recommendedTag: AgentModelModuleKind
    public var isDefault: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        provider: String,
        modelIdentifier: String,
        recommendedTag: AgentModelModuleKind = .thinking,
        isDefault: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.provider = provider
        self.modelIdentifier = modelIdentifier
        self.recommendedTag = recommendedTag
        self.isDefault = isDefault
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - AC-2, AC-4, AC-6: Конфигурация каталога моделей и цепочек фолбэка

/// Полная конфигурация каталога подключённых моделей и активных цепочек фолбэка по агентам и когнитивным модулям.
nonisolated public struct LLMModelCatalogConfiguration: Sendable, Equatable, Hashable, Codable {
    /// Список всех зарегистрированных пользователем моделей.
    public var models: [LLMModelDescriptor]

    /// Привязки активных моделей: `[agentCode: [moduleKindRaw: [orderedModelUUIDs]]]`.
    /// Порядок ID в массиве определяет приоритет: первый элемент — основная модель, последующие — цепочка фолбэка.
    public var moduleChainsByAgent: [String: [String: [UUID]]]

    public init(
        models: [LLMModelDescriptor] = [],
        moduleChainsByAgent: [String: [String: [UUID]]] = [:]
    ) {
        self.models = models
        self.moduleChainsByAgent = moduleChainsByAgent
    }

    /// Глобальная модель по умолчанию: модель с флагом `isDefault == true` или первая модель в каталоге.
    public var defaultModel: LLMModelDescriptor? {
        models.first(where: \.isDefault) ?? models.first
    }

    /// Возвращает явно сохранённый пользователем массив ID моделей для агента и модуля, либо `nil`, если модуль ещё не настраивался вручную.
    /// Позволяет отличить ненастроенный модуль (`nil` -> авто-подстановка `defaultModel`) от явно выключенного пользователем (`.some([])` -> `Models (0)` без скрытого фолбэка — `AC-1`).
    public func customConfiguredModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID]? {
        guard let rawIDs = moduleChainsByAgent[actorTag.code]?[module.rawValue] else {
            return nil
        }
        let registeredIDs = Set(models.map(\.id))
        return rawIDs.filter { registeredIDs.contains($0) }
    }

    /// Возвращает список активных ID моделей для указанного агента и модуля:
    /// - если пользователь явно настраивал модуль (включая явное выключение всех тумблеров до `[]`), возвращает ровно этот список;
    /// - если модуль ещё не настраивался (`nil`), возвращает `[defaultModel.id]` (при наличии модели по умолчанию в каталоге).
    public func explicitModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID] {
        if let customIDs = customConfiguredModelIDs(for: actorTag, module: module) {
            return customIDs
        }
        if let defaultModel {
            return [defaultModel.id]
        }
        return []
    }

    /// Проверяет, включена ли конкретная модель в активную цепочку указанного агента и модуля (`AC-1`).
    public func isModelExplicitlyEnabled(_ modelID: UUID, for actorTag: AgentActorTag, module: AgentModelModuleKind) -> Bool {
        explicitModelIDs(for: actorTag, module: module).contains(modelID)
    }

    /// Разрешает упорядоченную активную цепочку моделей для выполнения запроса и отображения на плитке (`AC-1`):
    /// 1. Если для модуля явно задан список моделей (даже пустой `[]` при выключенном тумблере), возвращает ровно эти модели без скрытого фолбэка.
    /// 2. Если модуль ещё не настраивался (`nil`), но в каталоге есть `defaultModel`, возвращает `[defaultModel]`.
    /// 3. Иначе возвращает пустой список (`Not Connected` / `Models (0)`).
    public func resolvedActiveChain(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        let activeIDs = explicitModelIDs(for: actorTag, module: module)
        guard !activeIDs.isEmpty else {
            return []
        }
        let modelMap = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
        return activeIDs.compactMap { modelMap[$0] }
    }

    /// Добавляет или обновляет модель в каталоге с сохранением инварианта единственности дефолтной модели.
    public mutating func upsertModel(_ descriptor: LLMModelDescriptor) {
        let wasCatalogEmpty = models.isEmpty
        var updatedDescriptor = descriptor
        if wasCatalogEmpty {
            updatedDescriptor.isDefault = true
        }

        if updatedDescriptor.isDefault {
            for index in models.indices {
                models[index].isDefault = false
            }
        }

        if let index = models.firstIndex(where: { $0.id == updatedDescriptor.id }) {
            models[index] = updatedDescriptor
        } else {
            models.append(updatedDescriptor)
        }

        if !models.isEmpty && !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }

        if wasCatalogEmpty {
            moduleChainsByAgent.removeAll()
        }
    }

    /// Назначает модель с указанным ID единственной моделью по умолчанию.
    public mutating func setDefaultModel(id: UUID) {
        let previousDefaultID = defaultModel?.id
        for index in models.indices {
            models[index].isDefault = (models[index].id == id)
        }
        guard let previousDefaultID, previousDefaultID != id else {
            return
        }
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules where chain == [previousDefaultID] {
                updatedModules[moduleRaw] = [id]
            }
            moduleChainsByAgent[agentCode] = updatedModules
        }
    }

    /// Удаляет модель из каталога и очищает ссылки на неё из цепочек всех агентов и модулей.
    public mutating func removeModel(id: UUID) {
        models.removeAll(where: { $0.id == id })

        if models.isEmpty {
            moduleChainsByAgent.removeAll()
            return
        }

        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules {
                updatedModules[moduleRaw] = chain.filter { $0 != id }
            }
            moduleChainsByAgent[agentCode] = updatedModules
        }

        if !models.isEmpty && !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }
    }

    /// Включает или выключает модель в цепочке указанного агента и модуля (`AC-1`, `AC-4`).
    /// При первом изменении отталкивается от текущей разрешённой цепочки (`explicitModelIDs`),
    /// поэтому выключение тумблера у `Default`-модели записывает явный пустой список `[]` (`Models (0)` / `Not Connected`).
    public mutating func setModelEnabled(
        _ isEnabled: Bool,
        modelID: UUID,
        for actorTag: AgentActorTag,
        module: AgentModelModuleKind
    ) {
        var agentChains = moduleChainsByAgent[actorTag.code] ?? [:]
        var chain = explicitModelIDs(for: actorTag, module: module)

        if isEnabled {
            if !chain.contains(modelID) {
                chain.append(modelID)
            }
        } else {
            chain.removeAll(where: { $0 == modelID })
        }

        agentChains[module.rawValue] = chain
        moduleChainsByAgent[actorTag.code] = agentChains
    }
}

// MARK: - AC-5: Доменные структуры диалога и потокового запроса

/// Мультимодальное изображение (`base64`), прикреплённое к сообщению диалога для отправки в LLM Vision API (`AC-6`).
nonisolated public struct LLMChatImageAttachment: Sendable, Equatable, Hashable, Codable {
    public let fileName: String
    public let mimeType: String
    public let base64Data: String

    public init(fileName: String, mimeType: String, base64Data: String) {
        self.fileName = fileName
        self.mimeType = mimeType
        self.base64Data = base64Data
    }
}

/// Доменная сущность сообщения диалога для отправки в LLM (включая мультимодальные изображения, вызовы и результаты инструментов ReAct-цикла — `AC-3`, `AC-6`).
nonisolated public struct LLMChatMessage: Sendable, Equatable, Hashable, Codable {
    public let role: ConversationMessageRole
    public let content: String
    /// Мультимодальные изображения (`base64`), прикреплённые к пользовательскому сообщению (`role == .user`).
    public let imageAttachments: [LLMChatImageAttachment]
    /// Вызовы инструментов, запрошенные ассистентом в этом шаге (`role == .agent`).
    public let toolCalls: [AgentToolCall]
    /// Идентификатор вызова инструмента, если это сообщение-ответ инструмента (`tool_result`).
    public let toolCallID: String?
    /// Имя инструмента, если это сообщение-ответ инструмента.
    public let toolName: String?
    /// Флаг ошибки исполнения инструмента для протокола Anthropic `is_error`.
    public let isToolError: Bool

    public init(
        role: ConversationMessageRole,
        content: String,
        imageAttachments: [LLMChatImageAttachment] = [],
        toolCalls: [AgentToolCall] = [],
        toolCallID: String? = nil,
        toolName: String? = nil,
        isToolError: Bool = false
    ) {
        self.role = role
        self.content = content
        self.imageAttachments = imageAttachments
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
        self.toolName = toolName
        self.isToolError = isToolError
    }

    /// Фабрика сообщения с результатом работы инструмента для возврата в LLM (`AC-3`, `AC-7`).
    public static func toolResult(_ result: AgentToolResult) -> LLMChatMessage {
        LLMChatMessage(
            role: .user,
            content: result.content,
            toolCalls: [],
            toolCallID: result.toolCallID,
            toolName: result.toolName,
            isToolError: result.isError
        )
    }

    /// Возвращает копию сообщения с обновлённым текстом `content`, сохраняя все метаданные протокола (`role`, `imageAttachments`, `toolCalls`, `toolCallID`, `toolName`, `isToolError`) без бойлерплейта (`100% DRY`).
    public func replacingContent(_ newContent: String) -> LLMChatMessage {
        LLMChatMessage(
            role: role,
            content: newContent,
            imageAttachments: imageAttachments,
            toolCalls: toolCalls,
            toolCallID: toolCallID,
            toolName: toolName,
            isToolError: isToolError
        )
    }
}

/// Детерминированные хинты серверного префиксного KV-кеширования Контура #1 (`SDD con-runtime-agent-caching AC-1, AC-2`).
nonisolated public struct LLMPromptCacheHints: Sendable, Equatable, Hashable, Codable {
    /// Детерминированный ключ маршрутизации (`SHA-256` от `sessionID + actorTag + moduleKind`) для sticky KV-routing в OpenAI (`prompt_cache_key`).
    public let promptCacheKey: String
    /// Хеш неизменной шапки (`systemPrompt + sorted tools`) для диагностики смены префикса в `JSONL`.
    public let prefixSignatureHash: String
    /// Флаг разрешения инъекции маркеров `cache_control: {"type": "ephemeral"}` (`true` по умолчанию).
    public let isExplicitBreakpointEnabled: Bool

    public init(
        promptCacheKey: String,
        prefixSignatureHash: String = "",
        isExplicitBreakpointEnabled: Bool = true
    ) {
        self.promptCacheKey = promptCacheKey
        self.prefixSignatureHash = prefixSignatureHash
        self.isExplicitBreakpointEnabled = isExplicitBreakpointEnabled
    }
}

/// Неизменяемый запрос к клиенту потокового вывода LLM.
nonisolated public struct LLMChatRequest: Sendable, Equatable, Hashable {
    public let model: LLMModelDescriptor
    public let apiKey: String
    public let messages: [LLMChatMessage]
    public let systemPrompt: String?
    public let tools: [AgentToolDefinition]
    public let cacheHints: LLMPromptCacheHints?

    public init(
        model: LLMModelDescriptor,
        apiKey: String,
        messages: [LLMChatMessage],
        systemPrompt: String? = nil,
        tools: [AgentToolDefinition] = [],
        cacheHints: LLMPromptCacheHints? = nil
    ) {
        self.model = model
        self.apiKey = apiKey
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.tools = tools
        self.cacheHints = cacheHints
    }
}

/// Нормализованная статистика расхода токенов одного обращения к LLM по конвенциям OpenTelemetry GenAI (`SDD AC-4, AC-5`).
nonisolated public struct LLMTokenUsage: Sendable, Equatable, Hashable, Codable {
    /// Общее количество входных токенов (`uncached + cacheRead + cacheCreation`).
    public let inputTokens: Int
    /// Количество сгенерированных выходных токенов (включая `reasoningOutputTokens`, если провайдер включает их в `completion_tokens`).
    public let outputTokens: Int
    /// Количество входных токенов, прочитанных из кэша промпта (`cached_tokens` / `cache_read_input_tokens`).
    public let cacheReadInputTokens: Int
    /// Количество входных токенов, записанных в кэш промпта (`cache_creation_input_tokens`).
    public let cacheCreationInputTokens: Int
    /// Количество токенов внутреннего рассуждения (`reasoning_tokens`), если провайдер возвращает их отдельно.
    public let reasoningOutputTokens: Int

    private enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case reasoningOutputTokens = "reasoning_output_tokens"
    }

    public init(
        inputTokens: Int,
        outputTokens: Int,
        cacheReadInputTokens: Int = 0,
        cacheCreationInputTokens: Int = 0,
        reasoningOutputTokens: Int = 0
    ) {
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
        self.cacheReadInputTokens = max(0, cacheReadInputTokens)
        self.cacheCreationInputTokens = max(0, cacheCreationInputTokens)
        self.reasoningOutputTokens = max(0, reasoningOutputTokens)
    }

    /// Некешированный остаток входных токенов (`inputTokens - cacheRead - cacheCreation`).
    public var uncachedInputTokens: Int {
        max(0, inputTokens - cacheReadInputTokens - cacheCreationInputTokens)
    }

    /// Суммарное количество токенов шага (`inputTokens + outputTokens`).
    public var totalTokens: Int {
        inputTokens + outputTokens
    }

    /// Доля попадания в кэш входного контекста (`0.0 ... 1.0`).
    public var cacheHitRate: Double {
        guard inputTokens > 0 else { return 0 }
        return min(1.0, max(0.0, Double(cacheReadInputTokens) / Double(inputTokens)))
    }

    /// Процент попадания в кэш в целых процентах (`0 ... 100`).
    public var cacheHitPercentage: Int {
        Int((cacheHitRate * 100.0).rounded())
    }

    public static let zero = LLMTokenUsage(
        inputTokens: 0,
        outputTokens: 0,
        cacheReadInputTokens: 0,
        cacheCreationInputTokens: 0,
        reasoningOutputTokens: 0
    )

    public static func + (lhs: LLMTokenUsage, rhs: LLMTokenUsage) -> LLMTokenUsage {
        LLMTokenUsage(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheReadInputTokens: lhs.cacheReadInputTokens + rhs.cacheReadInputTokens,
            cacheCreationInputTokens: lhs.cacheCreationInputTokens + rhs.cacheCreationInputTokens,
            reasoningOutputTokens: lhs.reasoningOutputTokens + rhs.reasoningOutputTokens
        )
    }
}

// MARK: - AC-6: Ошибки рантайма взаимодействия с LLM (LLMRuntimeError)

/// Ошибки взаимодействия с LLM, определяющие необходимость переключения на следующий фолбэк в цепочке (`AC-6`).
nonisolated public enum LLMRuntimeError: Error, Sendable, Equatable, LocalizedError {
    case noModelConfigured(module: AgentModelModuleKind)
    case missingAPIKey(modelTitle: String)
    case invalidEndpoint(provider: String)
    case authenticationFailed(modelTitle: String, message: String)
    case rateLimitedOrQuotaExhausted(statusCode: Int, message: String)
    case serverError(statusCode: Int, message: String)
    case networkFailure(message: String)

    /// Флаг, определяющий допустимость автоматического переключения на следующую модель в цепочке фолбэка (`AC-6`).
    /// Для `.noModelConfigured` фолбэк невозможен (`false`), для сетевых, серверных и квотных ошибок — обязателен (`true`).
    public var shouldTriggerFallback: Bool {
        switch self {
        case .noModelConfigured:
            return false
        case .missingAPIKey,
             .invalidEndpoint,
             .authenticationFailed,
             .rateLimitedOrQuotaExhausted,
             .serverError,
             .networkFailure:
            return true
        }
    }

    public var errorDescription: String? {
        switch self {
        case let .noModelConfigured(module):
            return "No active model configured for module [\(module.rawValue)]."
        case let .missingAPIKey(modelTitle):
            return "API Key is missing in Keychain for model \"\(modelTitle)\"."
        case let .invalidEndpoint(provider):
            return "Invalid or unsupported LLM endpoint provider: \"\(provider)\"."
        case let .authenticationFailed(modelTitle, message):
            return "Authentication failed for \"\(modelTitle)\": \(message)"
        case let .rateLimitedOrQuotaExhausted(statusCode, message):
            return "Rate limited or quota exhausted (status \(statusCode)): \(message)"
        case let .serverError(statusCode, message):
            return "Provider server error (status \(statusCode)): \(message)"
        case let .networkFailure(message):
            return "Network connection failed: \(message)"
        }
    }
}

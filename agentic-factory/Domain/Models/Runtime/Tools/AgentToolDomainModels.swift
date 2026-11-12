//
//  AgentToolDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/Tools
//  Чистые доменные модели инструментов кодинг-агента, JSON-схемы параметров, вызовов/результатов инструментов и потоковых событий ReAct-цикла (SDD AC-1, AC-3 / Clean Architecture / OCP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Централизованные токены системы инструментов и ReAct-цикла (Zero Magic Numbers & Strings)

/// Непереводимые канонические константы, ключи JSON Schema, лимиты и XML-маркеры контура инструментов (`AC-1..AC-7`).
nonisolated public enum AgentToolTokens: Sendable {
    // Имена базовых инструментов и команд делегирования резидентным саб-агентам
    public static let readFileToolName = "read_file"
    public static let writeFileToolName = "write_file"
    public static let editFileToolName = "edit_file"
    public static let searchCodebaseToolName = "search_codebase"
    public static let runCommandToolName = "run_command"
    public static let queryContextToolName = "query_context"
    public static let delegateSubagentToolName = "delegate_subagent"

    // Имена инструментов изолированного браузера [SA-4] Browser (con-runtime-hardened-browser AC-1, AC-3, AC-6, AC-7)
    public static let browserNavigateToolName = "browser_navigate"
    public static let browserSnapshotToolName = "browser_snapshot"
    public static let browserActToolName = "browser_act"
    public static let browserScreenshotToolName = "browser_screenshot"

    // Имена когнитивных инструментов маршрутизации графа ([THK] -> [DEC], [THK] -> [EXC] — SDD AC-2..AC-4)
    public static let consultDecisionToolName = "consult_decision"
    public static let delegateExecutionToolName = "delegate_execution"

    // Ключи параметров JSON Schema делегирования резидентным саб-агентам (delegate_subagent — AC-4)
    public static let agentParam = "agent"
    public static let objectiveParam = "objective"
    public static let targetContextNodesParam = "target_context_nodes"
    public static let allowedPathsParam = "allowed_paths"
    public static let resetContextParam = "reset_context"

    // Ключи параметров JSON Schema браузерных инструментов [SA-4] Browser (AC-2, AC-3, AC-6)
    public static let urlParam = "url"
    public static let horizonModeParam = "horizon_mode"
    public static let localPreviewPortParam = "local_preview_port"
    public static let actionParam = "action"
    public static let refParam = "ref"
    public static let valueParam = "value"
    public static let scrollDeltaYParam = "scroll_delta_y"
    public static let annotationsKey = "annotations"

    // Канонические маркеры протокола ответов узлов [DEC], [EXC] и [SA-4] Human Handoff (Zero Magic Strings)
    public static let decisionResolvedPrefix = "RESOLVED:"
    public static let decisionEscalateToUserPrefix = "ESCALATE_TO_USER:"
    public static let executionArchitecturalBlockerPrefix = "ARCHITECTURAL_BLOCKER:"
    public static let browserHumanHandoffRequiredPrefix = "HUMAN_HANDOFF_REQUIRED:"

    // Ключи параметров JSON Schema когнитивных переходов и consult_decision (AC-3)
    public static let questionParam = "question"
    public static let questionsParam = "questions"
    public static let optionsParam = "options"
    public static let contextSummaryParam = "context_summary"
    public static let contextSummaryCamelParam = "contextSummary"
    public static let escalationQuestionParam = "escalation_question"
    public static let escalationQuestionCamelParam = "escalationQuestion"
    public static let idParam = "id"
    public static let instructionsParam = "instructions"
    public static let criteriaParam = "criteria"
    public static let rubricLevelsParam = "rubric_levels"
    public static let rubricLevelsCamelParam = "rubricLevels"
    public static let trueDescriptionParam = "true_description"
    public static let falseDescriptionParam = "false_description"
    public static let keyParam = "key"
    public static let taskSpecificationParam = "task_specification"
    public static let targetFilesParam = "target_files"
    public static let verificationCommandParam = "verification_command"

    // Ключи параметров JSON Schema базовых инструментов
    public static let pathParam = "path"
    public static let startLineParam = "start_line"
    public static let endLineParam = "end_line"
    public static let contentParam = "content"
    public static let overwriteParam = "overwrite"
    public static let targetParam = "target"
    public static let replacementParam = "replacement"
    public static let queryParam = "query"
    public static let filePatternParam = "file_pattern"
    public static let modeParam = "mode"
    public static let commandParam = "command"
    public static let workingDirectoryParam = "working_directory"
    public static let timeoutMsParam = "timeout_ms"
    public static let nodeIDParam = "node_id"
    public static let depthParam = "depth"
    public static let includeASTParam = "include_ast"

    // Типы JSON Schema и общие ключи сетевых протоколов (OpenAI & Anthropic — 100% DRY)
    public static let objectSchemaType = "object"
    public static let arraySchemaType = "array"
    public static let stringSchemaType = "string"
    public static let integerSchemaType = "integer"
    public static let booleanSchemaType = "boolean"
    public static let schemaTypeKey = "type"
    public static let schemaDescriptionKey = "description"
    public static let schemaPropertiesKey = "properties"
    public static let schemaRequiredKey = "required"
    public static let schemaItemsKey = "items"
    public static let schemaEnumKey = "enum"
    public static let currentDirectoryDot = "."
    public static let globWildcard = "*"
    public static let newlineString = "\n"
    public static let singleSpaceString = " "
    public static let emptyJSONObject = "{}"

    public static let wireModelKey = "model"
    public static let wireStreamKey = "stream"
    public static let wireMessagesKey = "messages"
    public static let wireToolsKey = "tools"
    public static let wireRoleKey = "role"
    public static let wireContentKey = "content"
    public static let wireIDKey = "id"
    public static let wireIndexKey = "index"
    public static let wireNameKey = "name"
    public static let wireDeltaKey = "delta"
    public static let wireSystemRole = "system"
    public static let wireUserRole = "user"
    public static let wireAssistantRole = "assistant"
    public static let wireToolRole = "tool"
    public static let wireExtraContentKey = "extra_content"
    public static let wireGoogleVendorKey = "google"
    public static let wireThoughtSignatureSnakeKey = "thought_signature"
    public static let wireThoughtSignatureCamelKey = "thoughtSignature"
    public static let geminiSkipThoughtSignatureSentinel = "skip_thought_signature_validator"
    public static let geminiKeyword = "gemini"
    public static let googleKeyword = "google"

    // Режимы поиска search_codebase
    public static let searchModeGrep = "grep"
    public static let searchModeGlob = "glob"

    // Лимиты безопасности и пагинации
    public static let maxReadLines: Int = 800
    public static let maxOutputBytes: Int = 46_080
    public static let maxSearchMatches: Int = 100
    public static let maxSearchLinePreviewLength: Int = 240
    public static let defaultCommandTimeoutMs: Int = 30_000
    public static let minCommandTimeoutMs: Int = 500
    public static let maxCommandTimeoutMs: Int = 120_000
    public static let maxReActIterations: Int = 15
    public static let maxExecutionNodeIterations: Int = 10
    public static let maxGraphTransitionsPerTurn: Int = 16
    public static let cognitiveStepTargetPreviewMaxLength: Int = 80
    public static let cognitiveStepDetailSeparator = "\n\n---\n"

    // Исполняемая оболочка для run_command в песочнице
    public static let defaultShellExecutablePath = "/bin/zsh"
    public static let shellCommandFlag = "-c"

    // Игнорируемые служебные директории при поиске по коду
    public static let ignoredSearchDirectories: Set<String> = [
        ".git", ".build", "DerivedData", "node_modules", ".swiftpm", "xcuserdata",
        ".venv", "venv", "__pycache__", "target", "dist"
    ]

    // Форматирование строк статуса в потоке чата и логах
    public static let inlineChatToolPrefix = "▸ [TOOL]"
    public static let logToolPrefix = "[TOOL]"
    public static let truncationNoticeSuffix = "\n... [Output truncated to fit context budget]"

    // XML-теги системного промпта харнеса (AC-2)
    public static let rulesSectionOpenTag = "<project_and_global_rules>"
    public static let rulesSectionCloseTag = "</project_and_global_rules>"
    public static let availableSkillsOpenTag = "<available_skills>"
    public static let availableSkillsCloseTag = "</available_skills>"
    public static let skillItemOpenTag = "  <skill>"
    public static let skillItemCloseTag = "  </skill>"
    public static let skillNameOpenTag = "    <name>"
    public static let skillNameCloseTag = "</name>"
    public static let skillDescriptionOpenTag = "    <description>"
    public static let skillDescriptionCloseTag = "</description>"
    public static let skillLocationOpenTag = "    <location>"
    public static let skillLocationCloseTag = "</location>"
    public static let toolGuidelinesOpenTag = "<tool_use_guidelines>"
    public static let toolGuidelinesCloseTag = "</tool_use_guidelines>"
    public static let contextGraphIndexOpenTag = "<context_graph_index>"
    public static let contextGraphIndexCloseTag = "</context_graph_index>"
    public static let projectContextSliceOpenTagPrefix = "<project_context_slice"
    public static let projectContextSliceCloseTag = "</project_context_slice>"

    // Детерминированные маркеры жизненного цикла агентов и блока <subagent_memory_footprint> (AC-3, AC-11)
    public static let agentTurnStoppedByUserNotice = "[Turn stopped by user]"
    public static let subagentStoppedByUserNotice = "[Subagent stopped by user]"
    public static let subagentMemoryFootprintOpenTag = "<subagent_memory_footprint>"
    public static let subagentMemoryFootprintCloseTag = "</subagent_memory_footprint>"
    public static let subagentFootprintAgentPrefix = "agent: "
    public static let subagentFootprintStateSeparator = " | state: "
    public static let subagentFootprintWindowTokensSeparator = " | window_tokens: ~"
    public static let subagentFootprintKVCacheSeparator = " | kv_cache: "
    public static let subagentFootprintWarmValue = "warm"
    public static let subagentFootprintColdValue = "cold"
    public static let subagentFootprintContextNodesPrefix = "context_nodes: "
    public static let subagentFootprintFilesPrefix = "files_in_memory: "
    public static let subagentFootprintNoneValue = "none"
    public static let subagentFootprintReadSuffix = " (read)"
    public static let subagentFootprintModifiedSuffix = " (modified)"

    /// Форматирует компактную инлайн-строку статуса вызова инструмента для потока чата (`▸ [TOOL] read_file(path)` — `AC-7`).
    public static func formatInlineChatStatus(toolName: String, argumentSummary: String) -> String {
        let cleanSummary = argumentSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSummary.isEmpty {
            return "\n\(inlineChatToolPrefix) \(toolName)\n"
        }
        return "\n\(inlineChatToolPrefix) \(toolName)(\(cleanSummary))\n"
    }
}

// MARK: - Каноническое перечисление встроенных инструментов рабочей области и оркестрации (AC-1, AC-4 / OCP)

/// Канонический тип встроенного кодинг-инструмента агента (`CaseIterable`, `OCP`).
nonisolated public enum AgentToolKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case readFile = "read_file"
    case writeFile = "write_file"
    case editFile = "edit_file"
    case searchCodebase = "search_codebase"
    case runCommand = "run_command"
    case queryContext = "query_context"
    case delegateSubagent = "delegate_subagent"
    case browserNavigate = "browser_navigate"
    case browserSnapshot = "browser_snapshot"
    case browserAct = "browser_act"
    case browserScreenshot = "browser_screenshot"

    public var id: String { rawValue }

    /// Показывает, относится ли инструмент к изолированному браузерному контуру `[SA-4] Browser` (`con-runtime-hardened-browser AC-1`).
    public var isBrowserTool: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            return true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand, .queryContext, .delegateSubagent:
            return false
        }
    }

    /// Показывает, изменяет ли данный инструмент содержимое файла в рабочей области (`write_file` или `edit_file` — `100% DRY`).
    public var isFileMutation: Bool {
        self == .writeFile || self == .editFile
    }

    /// Показывает, работает ли данный инструмент с конкретным файлом рабочей области (`read_file`, `write_file`, `edit_file` — `100% DRY`).
    public var isFileOperation: Bool {
        self == .readFile || isFileMutation
    }

    /// Показывает, относится ли инструмент к чистым read-only инструментам исследования и ориентации (`read_file`, `search_codebase`, `query_context`, `browser_snapshot`, `browser_screenshot`).
    public var isReadOnlyDiscovery: Bool {
        switch self {
        case .readFile, .searchCodebase, .queryContext, .browserSnapshot, .browserScreenshot:
            return true
        case .writeFile, .editFile, .runCommand, .delegateSubagent, .browserNavigate, .browserAct:
            return false
        }
    }

    /// Показывает, разрешён ли прямой вызов инструмента внутри узла `[THK]` при активном узле исполнения `[EXC]` (`SDD AC-2`, `AC-4`).
    /// Узел `[THK]` может исследовать контекст (`read_file`, `search_codebase`, `query_context`), вносить точечные правки в существующие файлы (`edit_file`)
    /// и оркестрировать резидентных саб-агентов (`delegate_subagent`), а создание новых файлов (`write_file`), shell-команды (`run_command`) и браузерные действия делегируются в `[EXC]` или `[SA-4]`.
    public var isAllowedInThinkingWhenExecutionActive: Bool {
        switch self {
        case .readFile, .searchCodebase, .queryContext, .editFile, .delegateSubagent, .browserSnapshot, .browserScreenshot:
            return true
        case .writeFile, .runCommand, .browserNavigate, .browserAct:
            return false
        }
    }
}

// MARK: - Схема описания инструмента и его параметров (AgentToolDefinition & Рекурсивная JSON Schema — AC-3)

/// Описание одного свойства входного JSON-объекта параметров инструмента с поддержкой рекурсивных схем (`enum`, `items`, `properties`, `required` — `AC-3`).
nonisolated public struct AgentToolParameterProperty: Codable, Sendable, Equatable, Hashable {
    public let name: String
    public let type: String
    public let description: String
    public let enumValues: [String]?
    public let items: AgentToolSchemaItems?
    public let properties: [AgentToolParameterProperty]?
    public let requiredParameters: [String]?

    public enum CodingKeys: String, CodingKey {
        case name
        case type
        case description
        case enumValues
        case items
        case properties
        case requiredParameters
    }

    private enum AliasCodingKeys: String, CodingKey {
        case schemaEnum = "enum"
        case schemaRequired = "required"
    }

    public init(
        name: String,
        type: String,
        description: String,
        enumValues: [String]? = nil,
        items: AgentToolSchemaItems? = nil,
        properties: [AgentToolParameterProperty]? = nil,
        requiredParameters: [String]? = nil
    ) {
        self.name = name
        self.type = type
        self.description = description
        self.enumValues = enumValues
        self.items = items
        self.properties = properties
        self.requiredParameters = requiredParameters
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let aliasContainer = try decoder.container(keyedBy: AliasCodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.type = try container.decode(String.self, forKey: .type)
        self.description = try container.decode(String.self, forKey: .description)
        self.enumValues = try container.decodeIfPresent([String].self, forKey: .enumValues)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaEnum)
        self.items = try container.decodeIfPresent(AgentToolSchemaItems.self, forKey: .items)
        self.properties = try container.decodeIfPresent([AgentToolParameterProperty].self, forKey: .properties)
        self.requiredParameters = try container.decodeIfPresent([String].self, forKey: .requiredParameters)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaRequired)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(type, forKey: .type)
        try container.encode(description, forKey: .description)
        try container.encodeIfPresent(enumValues, forKey: .enumValues)
        try container.encodeIfPresent(items, forKey: .items)
        try container.encodeIfPresent(properties, forKey: .properties)
        try container.encodeIfPresent(requiredParameters, forKey: .requiredParameters)
    }

    /// Единое рекурсивное представление свойства в формате JSON Schema (без пустых `properties: {}`, чтобы валидатор Gemini Function Calling работал без ошибок).
    public var schemaDictionary: [String: Any] {
        AgentToolSchemaItems.buildSchemaDictionary(
            type: type,
            description: description,
            enumValues: enumValues,
            items: items,
            properties: properties,
            requiredParameters: requiredParameters
        )
    }

    /// Рекурсивно трансформирует `description` на всех уровнях вложенности свойства (`100% DRY`).
    public func mappingDescriptions(_ transform: (String) -> String) -> AgentToolParameterProperty {
        AgentToolParameterProperty(
            name: name,
            type: type,
            description: transform(description),
            enumValues: enumValues,
            items: items?.mappingDescriptions(transform),
            properties: properties?.map { $0.mappingDescriptions(transform) },
            requiredParameters: requiredParameters
        )
    }
}

/// Универсальная декларация инструмента для сериализации в `tools` (OpenAI / Anthropic — `AC-1`, `AC-3`).
nonisolated public struct AgentToolDefinition: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { name }
    public let name: String
    public let description: String
    public let properties: [AgentToolParameterProperty]
    public let requiredParameters: [String]
    public let annotations: MCPToolAnnotationHints?

    private enum CodingKeys: String, CodingKey {
        case name
        case description
        case properties
        case requiredParameters
        case annotations
    }

    public init(
        name: String,
        description: String,
        properties: [AgentToolParameterProperty],
        requiredParameters: [String] = [],
        annotations: MCPToolAnnotationHints? = nil
    ) {
        self.name = name
        self.description = description
        self.properties = properties
        self.requiredParameters = requiredParameters
        self.annotations = annotations
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decode(String.self, forKey: .description)
        self.properties = try container.decode([AgentToolParameterProperty].self, forKey: .properties)
        self.requiredParameters = try container.decodeIfPresent([String].self, forKey: .requiredParameters) ?? []
        self.annotations = try container.decodeIfPresent(MCPToolAnnotationHints.self, forKey: .annotations)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(properties, forKey: .properties)
        try container.encode(requiredParameters, forKey: .requiredParameters)
        try container.encodeIfPresent(annotations, forKey: .annotations)
    }

    /// Единое представление JSON Schema входных параметров (`parameters` в OpenAI / `input_schema` в Anthropic — `100% DRY`).
    public var inputSchemaDictionary: [String: Any] {
        var propsDict: [String: Any] = [:]
        for prop in properties {
            propsDict[prop.name] = prop.schemaDictionary
        }
        return [
            AgentToolTokens.schemaTypeKey: AgentToolTokens.objectSchemaType,
            AgentToolTokens.schemaPropertiesKey: propsDict,
            AgentToolTokens.schemaRequiredKey: requiredParameters
        ]
    }
}

// MARK: - Вызов инструмента и результат выполнения (AgentToolCall & AgentToolResult)

/// Запрос модели на вызов конкретного инструмента с JSON-строкой аргументов и опциональной криптографической подписью мысли (`thought_signature` для Gemini 3.x — `AC-3`, `AC-7`).
nonisolated public struct AgentToolCall: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let toolName: String
    public let argumentsJSON: String
    public let thoughtSignature: String?

    public init(
        id: String,
        toolName: String,
        argumentsJSON: String,
        thoughtSignature: String? = nil
    ) {
        self.id = id
        self.toolName = toolName
        self.argumentsJSON = argumentsJSON
        self.thoughtSignature = thoughtSignature
    }
}

/// Детерминированный результат выполнения инструмента для возврата в LLM и обновления `Inspector` (`AC-4..AC-7`).
nonisolated public struct AgentToolResult: Codable, Sendable, Equatable, Hashable {
    public let toolCallID: String
    public let toolName: String
    public let content: String
    public let isError: Bool
    public let modifiedRelativePaths: [String]

    public init(
        toolCallID: String,
        toolName: String,
        content: String,
        isError: Bool = false,
        modifiedRelativePaths: [String] = []
    ) {
        self.toolCallID = toolCallID
        self.toolName = toolName
        self.content = content
        self.isError = isError
        self.modifiedRelativePaths = modifiedRelativePaths
    }
}

// MARK: - Унифицированное событие потокового ответа LLM (LLMStreamEvent)

/// Событие потокового ответа LLM: текстовый дельта-фрагмент, собранный вызов инструмента либо финальная сводка токенов (`AC-3`, `AC-5`).
nonisolated public enum LLMStreamEvent: Sendable, Equatable, Hashable {
    case textDelta(String)
    case toolCall(AgentToolCall)
    case usage(LLMTokenUsage)
}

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
    // Имена базовых инструментов
    public static let readFileToolName = "read_file"
    public static let writeFileToolName = "write_file"
    public static let editFileToolName = "edit_file"
    public static let searchCodebaseToolName = "search_codebase"
    public static let runCommandToolName = "run_command"

    // Ключи параметров JSON Schema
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

    // Типы JSON Schema и общие ключи сетевых протоколов (OpenAI & Anthropic — 100% DRY)
    public static let objectSchemaType = "object"
    public static let stringSchemaType = "string"
    public static let integerSchemaType = "integer"
    public static let booleanSchemaType = "boolean"
    public static let schemaTypeKey = "type"
    public static let schemaDescriptionKey = "description"
    public static let schemaPropertiesKey = "properties"
    public static let schemaRequiredKey = "required"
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

    // Исполняемая оболочка для run_command в песочнице
    public static let defaultShellExecutablePath = "/bin/zsh"
    public static let shellCommandFlag = "-c"

    // Игнорируемые служебные директории при поиске по коду
    public static let ignoredSearchDirectories: Set<String> = [
        ".git", ".build", "DerivedData", "node_modules", ".swiftpm", "xcuserdata"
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

    /// Форматирует компактную инлайн-строку статуса вызова инструмента для потока чата (`▸ [TOOL] read_file(path)` — `AC-7`).
    public static func formatInlineChatStatus(toolName: String, argumentSummary: String) -> String {
        let cleanSummary = argumentSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSummary.isEmpty {
            return "\n\(inlineChatToolPrefix) \(toolName)\n"
        }
        return "\n\(inlineChatToolPrefix) \(toolName)(\(cleanSummary))\n"
    }
}

// MARK: - Каноническое перечисление 5 базовых кодинг-инструментов (AC-1 / OCP)

/// Канонический тип встроенного кодинг-инструмента агента (`CaseIterable`, `OCP`).
nonisolated public enum AgentToolKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case readFile = "read_file"
    case writeFile = "write_file"
    case editFile = "edit_file"
    case searchCodebase = "search_codebase"
    case runCommand = "run_command"

    public var id: String { rawValue }

    /// Декларативная схема инструмента по умолчанию для передачи в LLM (`tools` — `AC-1`, `AC-3`).
    public var defaultDefinition: AgentToolDefinition {
        switch self {
        case .readFile:
            return AgentToolDefinition(
                name: rawValue,
                description: "Read UTF-8 file contents with 1-based line numbers. Returns at most \(AgentToolTokens.maxReadLines) lines per call.",
                properties: [
                    AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Relative workspace path or absolute active skill path."),
                    AgentToolParameterProperty(name: AgentToolTokens.startLineParam, type: AgentToolTokens.integerSchemaType, description: "Optional 1-based start line (inclusive)."),
                    AgentToolParameterProperty(name: AgentToolTokens.endLineParam, type: AgentToolTokens.integerSchemaType, description: "Optional 1-based end line (inclusive).")
                ],
                requiredParameters: [AgentToolTokens.pathParam]
            )
        case .writeFile:
            return AgentToolDefinition(
                name: rawValue,
                description: "Create a new file or overwrite an existing file inside the workspace.",
                properties: [
                    AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Relative or canonical path inside the workspace."),
                    AgentToolParameterProperty(name: AgentToolTokens.contentParam, type: AgentToolTokens.stringSchemaType, description: "Full UTF-8 text content to write."),
                    AgentToolParameterProperty(name: AgentToolTokens.overwriteParam, type: AgentToolTokens.booleanSchemaType, description: "Whether to overwrite if the file already exists (default true).")
                ],
                requiredParameters: [AgentToolTokens.pathParam, AgentToolTokens.contentParam]
            )
        case .editFile:
            return AgentToolDefinition(
                name: rawValue,
                description: "Replace an exact contiguous target string in an existing workspace file with a replacement string.",
                properties: [
                    AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Relative or canonical path inside the workspace."),
                    AgentToolParameterProperty(name: AgentToolTokens.targetParam, type: AgentToolTokens.stringSchemaType, description: "Exact existing text block to find and replace."),
                    AgentToolParameterProperty(name: AgentToolTokens.replacementParam, type: AgentToolTokens.stringSchemaType, description: "Replacement text block.")
                ],
                requiredParameters: [AgentToolTokens.pathParam, AgentToolTokens.targetParam, AgentToolTokens.replacementParam]
            )
        case .searchCodebase:
            return AgentToolDefinition(
                name: rawValue,
                description: "Search files in the workspace by text content ('grep') or file name substring ('glob').",
                properties: [
                    AgentToolParameterProperty(name: AgentToolTokens.queryParam, type: AgentToolTokens.stringSchemaType, description: "Search substring or pattern."),
                    AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Optional subdirectory relative path to scope the search."),
                    AgentToolParameterProperty(name: AgentToolTokens.filePatternParam, type: AgentToolTokens.stringSchemaType, description: "Optional file extension or substring filter (e.g. '.swift')."),
                    AgentToolParameterProperty(name: AgentToolTokens.modeParam, type: AgentToolTokens.stringSchemaType, description: "Search mode: 'grep' (default) or 'glob'.")
                ],
                requiredParameters: [AgentToolTokens.queryParam]
            )
        case .runCommand:
            return AgentToolDefinition(
                name: rawValue,
                description: "Execute a shell command inside the Seatbelt process sandbox rooted at the workspace.",
                properties: [
                    AgentToolParameterProperty(name: AgentToolTokens.commandParam, type: AgentToolTokens.stringSchemaType, description: "Shell command line to execute via /bin/zsh -c."),
                    AgentToolParameterProperty(name: AgentToolTokens.workingDirectoryParam, type: AgentToolTokens.stringSchemaType, description: "Optional relative subdirectory inside the workspace."),
                    AgentToolParameterProperty(name: AgentToolTokens.timeoutMsParam, type: AgentToolTokens.integerSchemaType, description: "Optional timeout in milliseconds (default \(AgentToolTokens.defaultCommandTimeoutMs)).")
                ],
                requiredParameters: [AgentToolTokens.commandParam]
            )
        }
    }
}

// MARK: - Схема описания инструмента и его параметров (AgentToolDefinition)

/// Описание одного свойства входного JSON-объекта параметров инструмента.
nonisolated public struct AgentToolParameterProperty: Codable, Sendable, Equatable, Hashable {
    public let name: String
    public let type: String
    public let description: String

    public init(name: String, type: String, description: String) {
        self.name = name
        self.type = type
        self.description = description
    }
}

/// Универсальная декларация инструмента для сериализации в `tools` (OpenAI / Anthropic — `AC-1`, `AC-3`).
nonisolated public struct AgentToolDefinition: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { name }
    public let name: String
    public let description: String
    public let properties: [AgentToolParameterProperty]
    public let requiredParameters: [String]

    public init(
        name: String,
        description: String,
        properties: [AgentToolParameterProperty],
        requiredParameters: [String] = []
    ) {
        self.name = name
        self.description = description
        self.properties = properties
        self.requiredParameters = requiredParameters
    }

    /// Единое представление JSON Schema входных параметров (`parameters` в OpenAI / `input_schema` в Anthropic — `100% DRY`).
    public var inputSchemaDictionary: [String: Any] {
        var propsDict: [String: Any] = [:]
        for prop in properties {
            propsDict[prop.name] = [
                AgentToolTokens.schemaTypeKey: prop.type,
                AgentToolTokens.schemaDescriptionKey: prop.description
            ]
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

/// Событие потокового ответа LLM: текстовый дельта-фрагмент либо собранный вызов инструмента (`AC-3`).
nonisolated public enum LLMStreamEvent: Sendable, Equatable, Hashable {
    case textDelta(String)
    case toolCall(AgentToolCall)
}

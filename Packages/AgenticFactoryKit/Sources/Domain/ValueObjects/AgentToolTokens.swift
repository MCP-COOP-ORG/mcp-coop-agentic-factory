// ABOUTME: Domain/ValueObjects/AgentToolTokens.swift
// ROLE: Токены, лимиты, XML-маркеры и канонический enum встроенных инструментов кодинг-агента (AgentToolKind).
// BOUNDARIES: Запрещены исполнители инструментов (ToolExecutors) и системные I/O операции.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Непереводимые канонические константы, ключи JSON Schema, лимиты и XML-маркеры контура инструментов.
package enum AgentToolTokens: Sendable {
    // Имена базовых инструментов и команд делегирования
    package static let readFileToolName = "read_file"
    package static let writeFileToolName = "write_file"
    package static let editFileToolName = "edit_file"
    package static let searchCodebaseToolName = "search_codebase"
    package static let runCommandToolName = "run_command"
    package static let queryContextToolName = "query_context"
    package static let delegateSubagentToolName = "delegate_subagent"

    // Имена инструментов изолированного браузера [SA-4] Browser
    package static let browserNavigateToolName = "browser_navigate"
    package static let browserSnapshotToolName = "browser_snapshot"
    package static let browserActToolName = "browser_act"
    package static let browserScreenshotToolName = "browser_screenshot"

    // Имена когнитивных инструментов маршрутизации графа
    package static let consultDecisionToolName = "consult_decision"
    package static let delegateExecutionToolName = "delegate_execution"

    // Ключи параметров JSON Schema делегирования саб-агентам
    package static let agentParam = "agent"
    package static let objectiveParam = "objective"
    package static let targetContextNodesParam = "target_context_nodes"
    package static let allowedPathsParam = "allowed_paths"
    package static let resetContextParam = "reset_context"

    // Ключи параметров JSON Schema браузерных инструментов
    package static let urlParam = "url"
    package static let horizonModeParam = "horizon_mode"
    package static let localPreviewPortParam = "local_preview_port"
    package static let actionParam = "action"
    package static let refParam = "ref"
    package static let valueParam = "value"
    package static let scrollDeltaYParam = "scroll_delta_y"
    package static let annotationsKey = "annotations"

    // Маркеры протокола ответов узлов
    package static let decisionResolvedPrefix = "RESOLVED:"
    package static let decisionEscalateToUserPrefix = "ESCALATE_TO_USER:"
    package static let executionArchitecturalBlockerPrefix = "ARCHITECTURAL_BLOCKER:"
    package static let browserHumanHandoffRequiredPrefix = "HUMAN_HANDOFF_REQUIRED:"

    // Ключи параметров JSON Schema когнитивных переходов
    package static let questionParam = "question"
    package static let questionsParam = "questions"
    package static let optionsParam = "options"
    package static let contextSummaryParam = "context_summary"
    package static let contextSummaryCamelParam = "contextSummary"
    package static let escalationQuestionParam = "escalation_question"
    package static let escalationQuestionCamelParam = "escalationQuestion"
    package static let idParam = "id"
    package static let instructionsParam = "instructions"
    package static let criteriaParam = "criteria"
    package static let rubricLevelsParam = "rubric_levels"
    package static let rubricLevelsCamelParam = "rubricLevels"
    package static let trueDescriptionParam = "true_description"
    package static let falseDescriptionParam = "false_description"
    package static let keyParam = "key"
    package static let taskSpecificationParam = "task_specification"
    package static let targetFilesParam = "target_files"
    package static let verificationCommandParam = "verification_command"

    // Ключи параметров JSON Schema базовых инструментов
    package static let pathParam = "path"
    package static let startLineParam = "start_line"
    package static let endLineParam = "end_line"
    package static let contentParam = "content"
    package static let overwriteParam = "overwrite"
    package static let targetParam = "target"
    package static let replacementParam = "replacement"
    package static let queryParam = "query"
    package static let filePatternParam = "file_pattern"
    package static let modeParam = "mode"
    package static let commandParam = "command"
    package static let workingDirectoryParam = "working_directory"
    package static let timeoutMsParam = "timeout_ms"
    package static let nodeIDParam = "node_id"
    package static let depthParam = "depth"
    package static let includeASTParam = "include_ast"

    // Типы JSON Schema
    package static let objectSchemaType = "object"
    package static let arraySchemaType = "array"
    package static let stringSchemaType = "string"
    package static let integerSchemaType = "integer"
    package static let booleanSchemaType = "boolean"
    package static let schemaTypeKey = "type"
    package static let schemaDescriptionKey = "description"
    package static let schemaPropertiesKey = "properties"
    package static let schemaRequiredKey = "required"
    package static let schemaItemsKey = "items"
    package static let schemaEnumKey = "enum"
    package static let currentDirectoryDot = "."
    package static let globWildcard = "*"
    package static let newlineString = "\n"
    package static let singleSpaceString = " "
    package static let emptyJSONObject = "{}"

    package static let wireModelKey = "model"
    package static let wireStreamKey = "stream"
    package static let wireMessagesKey = "messages"
    package static let wireToolsKey = "tools"
    package static let wireRoleKey = "role"
    package static let wireContentKey = "content"
    package static let wireIDKey = "id"
    package static let wireIndexKey = "index"
    package static let wireNameKey = "name"
    package static let wireDeltaKey = "delta"
    package static let wireSystemRole = "system"
    package static let wireUserRole = "user"
    package static let wireAssistantRole = "assistant"
    package static let wireToolRole = "tool"
    package static let wireExtraContentKey = "extra_content"
    package static let wireGoogleVendorKey = "google"
    package static let wireThoughtSignatureSnakeKey = "thought_signature"
    package static let wireThoughtSignatureCamelKey = "thoughtSignature"
    package static let geminiSkipThoughtSignatureSentinel = "skip_thought_signature_validator"
    package static let geminiKeyword = "gemini"
    package static let googleKeyword = "google"

    // Режимы поиска search_codebase
    package static let searchModeGrep = "grep"
    package static let searchModeGlob = "glob"

    // Лимиты безопасности и пагинации
    package static let maxReadLines: Int = 800
    package static let maxOutputBytes: Int = 46_080
    package static let maxSearchMatches: Int = 100
    package static let maxSearchLinePreviewLength: Int = 240
    package static let defaultCommandTimeoutMs: Int = 30_000
    package static let minCommandTimeoutMs: Int = 500
    package static let maxCommandTimeoutMs: Int = 120_000
    package static let maxReActIterations: Int = 15
    package static let maxExecutionNodeIterations: Int = 10
    package static let maxGraphTransitionsPerTurn: Int = 16
    package static let cognitiveStepTargetPreviewMaxLength: Int = 80
    package static let cognitiveStepDetailSeparator = "\n\n---\n"

    package static let defaultShellExecutablePath = "/bin/zsh"
    package static let shellCommandFlag = "-c"

    package static let ignoredSearchDirectories: Set<String> = [
        ".git", ".build", "DerivedData", "node_modules", ".swiftpm", "xcuserdata",
        ".venv", "venv", "__pycache__", "target", "dist"
    ]

    package static let inlineChatToolPrefix = "▸ [TOOL]"
    package static let logToolPrefix = "[TOOL]"
    package static let truncationNoticeSuffix = "\n... [Output truncated to fit context budget]"

    // XML-теги системного промпта харнеса
    package static let rulesSectionOpenTag = "<project_and_global_rules>"
    package static let rulesSectionCloseTag = "</project_and_global_rules>"
    package static let availableSkillsOpenTag = "<available_skills>"
    package static let availableSkillsCloseTag = "</available_skills>"
    package static let skillItemOpenTag = "  <skill>"
    package static let skillItemCloseTag = "  </skill>"
    package static let skillNameOpenTag = "    <name>"
    package static let skillNameCloseTag = "</name>"
    package static let skillDescriptionOpenTag = "    <description>"
    package static let skillDescriptionCloseTag = "</description>"
    package static let skillLocationOpenTag = "    <location>"
    package static let skillLocationCloseTag = "</location>"
    package static let toolGuidelinesOpenTag = "<tool_use_guidelines>"
    package static let toolGuidelinesCloseTag = "</tool_use_guidelines>"
    package static let contextGraphIndexOpenTag = "<context_graph_index>"
    package static let contextGraphIndexCloseTag = "</context_graph_index>"
    package static let projectContextSliceOpenTagPrefix = "<project_context_slice"
    package static let projectContextSliceCloseTag = "</project_context_slice>"

    // Маркеры блока <subagent_memory_footprint>
    package static let agentTurnStoppedByUserNotice = "[Turn stopped by user]"
    package static let subagentStoppedByUserNotice = "[Subagent stopped by user]"
    package static let subagentMemoryFootprintOpenTag = "<subagent_memory_footprint>"
    package static let subagentMemoryFootprintCloseTag = "</subagent_memory_footprint>"
    package static let subagentFootprintAgentPrefix = "agent: "
    package static let subagentFootprintStateSeparator = " | state: "
    package static let subagentFootprintWindowTokensSeparator = " | window_tokens: ~"
    package static let subagentFootprintKVCacheSeparator = " | kv_cache: "
    package static let subagentFootprintWarmValue = "warm"
    package static let subagentFootprintColdValue = "cold"
    package static let subagentFootprintContextNodesPrefix = "context_nodes: "
    package static let subagentFootprintFilesPrefix = "files_in_memory: "
    package static let subagentFootprintNoneValue = "none"
    package static let subagentFootprintReadSuffix = " (read)"
    package static let subagentFootprintModifiedSuffix = " (modified)"

    /// Форматирует инлайн-строку статуса вызова инструмента для потока чата.
    package static func formatInlineChatStatus(toolName: String, argumentSummary: String) -> String {
        let cleanSummary = argumentSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanSummary.isEmpty {
            return "\n\(inlineChatToolPrefix) \(toolName)\n"
        }
        return "\n\(inlineChatToolPrefix) \(toolName)(\(cleanSummary))\n"
    }
}

/// Канонический тип встроенного кодинг-инструмента агента.
package enum AgentToolKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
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

    package var id: String { rawValue }

    package var isBrowserTool: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            return true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand, .queryContext, .delegateSubagent:
            return false
        }
    }

    package var isFileMutation: Bool {
        self == .writeFile || self == .editFile
    }

    package var isFileOperation: Bool {
        self == .readFile || isFileMutation
    }

    package var isReadOnlyDiscovery: Bool {
        switch self {
        case .readFile, .searchCodebase, .queryContext, .browserSnapshot, .browserScreenshot:
            return true
        case .writeFile, .editFile, .runCommand, .delegateSubagent, .browserNavigate, .browserAct:
            return false
        }
    }

    package var isAllowedInThinkingWhenExecutionActive: Bool {
        switch self {
        case .readFile, .searchCodebase, .queryContext, .editFile, .delegateSubagent, .browserSnapshot, .browserScreenshot:
            return true
        case .writeFile, .runCommand, .browserNavigate, .browserAct:
            return false
        }
    }
}

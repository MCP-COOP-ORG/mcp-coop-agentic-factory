// ABOUTME: Domain/ValueObjects/AgentToolTokens.swift
// ROLE: Токены, лимиты, XML-маркеры и канонический enum встроенных инструментов кодинг-агента (AgentToolKind).
// BOUNDARIES: Запрещены исполнители инструментов (ToolExecutors) и системные I/O операции.
// CONTEXT: Канонические имена инструментов, ключи JSON Schema, разделители текста и XML-теги системного промпта.

import Foundation

/// Непереводимые канонические константы, ключи JSON Schema, лимиты и XML-маркеры контура инструментов.
package enum AgentToolTokens: Sendable {
    /// Имена базовых инструментов и команд делегирования
    package static let readFileToolName = "read_file"
    package static let writeFileToolName = "write_file"
    package static let editFileToolName = "edit_file"
    package static let runCommandToolName = "run_command"
    package static let queryContextToolName = "query_context"
    package static let delegateSubagentToolName = "delegate_subagent"
    package static let searchRoleBlueprintsToolName = "search_role_blueprints"
    package static let completeHandoffToolName = "complete_handoff"
    package static let advancePhaseToolName = "advance_phase"

    /// Имена инструментов изолированного браузера Browser
    package static let browserActToolName = "browser_act"

    /// Имена когнитивных инструментов маршрутизации графа
    package static let consultDecisionToolName = "consult_decision"

    // Ключи параметров JSON Schema делегирования и хэндоффов
    package static let agentParam = "agent"
    package static let agentIDParam = "agent_id"
    package static let objectiveParam = "objective"
    package static let targetContextNodesParam = "target_context_nodes"
    package static let allowedPathsParam = "allowed_paths"
    package static let resetContextParam = "reset_context"
    package static let inputHandoffIDsParam = "input_handoff_ids"
    package static let verifierAgentIDParam = "verifier_agent_id"
    package static let workspaceModeParam = "workspace_mode"
    package static let skillParametersParam = "skill_parameters"
    package static let departmentParam = "department"
    package static let limitParam = "limit"
    package static let statusParam = "status"
    package static let headlineParam = "headline"
    package static let summaryParam = "summary"
    package static let exactAnchorsParam = "exact_anchors"
    package static let openRisksParam = "open_risks"
    package static let targetPhaseParam = "target_phase"
    package static let reasonParam = "reason"

    // Ключи параметров JSON Schema браузерных инструментов
    package static let urlParam = "url"
    package static let horizonModeParam = "horizon_mode"
    package static let localPreviewPortParam = "local_preview_port"
    package static let actionParam = "action"
    package static let refParam = "ref"
    package static let valueParam = "value"
    package static let scrollDeltaYParam = "scroll_delta_y"

    // Маркеры протокола ответов узлов
    package static let executionArchitecturalBlockerPrefix = "ARCHITECTURAL_BLOCKER:"
    package static let browserHumanHandoffRequiredPrefix = "HUMAN_HANDOFF_REQUIRED:"

    // Ключи параметров JSON Schema когнитивных переходов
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
    package static let stringSchemaType = "string"
    package static let schemaTypeKey = "type"
    package static let schemaDescriptionKey = "description"
    package static let schemaPropertiesKey = "properties"
    package static let schemaRequiredKey = "required"
    package static let schemaItemsKey = "items"
    package static let schemaEnumKey = "enum"
    package static let currentDirectoryDot = "."
    package static let newlineCharacter: Character = "\n"
    package static let newlineString = "\n"
    package static let paragraphSeparator = "\n\n"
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
    package static let maxOutputBytes: Int = 46080
    package static let maxSearchMatches: Int = 100
    package static let maxSearchLinePreviewLength: Int = 240
    package static let defaultCommandTimeoutMs: Int = 30000
    package static let minCommandTimeoutMs: Int = 500
    package static let maxCommandTimeoutMs: Int = 120_000
    package static let maxReActIterations: Int = 15
    package static let maxExecutionNodeIterations: Int = 10
    package static let maxGraphTransitionsPerTurn: Int = 16
    package static let defaultMaxDelegationDepth: Int = 1
    package static let minDelegationDepth: Int = 0
    package static let maxConfigurableDelegationDepth: Int = 3
    package static let defaultRoleSearchLimit: Int = 15
    package static let handoffHeadlineMaxLength: Int = 120
    package static let cognitiveStepTargetPreviewMaxLength: Int = 80
    package static let cognitiveStepDetailSeparator = "\n\n---\n"

    package static let defaultShellExecutablePath = "/bin/zsh"
    package static let microVMShellExecutablePath = "/bin/bash"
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

    // Лимиты длины описаний MCP-инструментов и параметров (защита от tool poisoning)
    package static let mcpMaxToolDescriptionCharacters: Int = 512
    package static let mcpMaxParameterDescriptionCharacters: Int = 256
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
    case searchRoleBlueprints = "search_role_blueprints"
    case completeHandoff = "complete_handoff"
    case advancePhase = "advance_phase"
    case browserNavigate = "browser_navigate"
    case browserSnapshot = "browser_snapshot"
    case browserAct = "browser_act"
    case browserScreenshot = "browser_screenshot"

    package var id: String {
        rawValue
    }

    package var isBrowserTool: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand, .queryContext,
             .delegateSubagent, .searchRoleBlueprints, .completeHandoff, .advancePhase:
            false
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
        case .readFile, .searchCodebase, .queryContext, .searchRoleBlueprints, .browserSnapshot, .browserScreenshot:
            true
        case .writeFile, .editFile, .runCommand, .delegateSubagent, .completeHandoff, .advancePhase,
             .browserNavigate, .browserAct:
            false
        }
    }

    package var isAllowedInThinkingWhenExecutionActive: Bool {
        switch self {
        case .readFile, .searchCodebase, .queryContext, .editFile, .delegateSubagent,
             .searchRoleBlueprints, .completeHandoff, .advancePhase, .browserSnapshot, .browserScreenshot:
            true
        case .writeFile, .runCommand, .browserNavigate, .browserAct:
            false
        }
    }
}

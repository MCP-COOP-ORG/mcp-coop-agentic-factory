//
//  SystemHarnessTokens.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Tokens
//  Централизованный реестр констант, имён файлов ресурсов бандла, идентификаторов графов и типизированных плейсхолдеров шаблонов системного харнеса (SDD AC-1, AC-3 / Zero Magic Numbers & Strings / Sendable)
//

import Foundation

/// Единый реестр непереводимых токенов модуля `SystemHarness` (`AC-3` / `100% Zero Magic Strings`).
nonisolated public enum SystemHarnessTokens: Sendable {
    // MARK: - Навигация по ресурсам бандла и папок датасета (AC-1)

    public static let moduleFolderName = "SystemHarness"
    public static let datasetSubdirectoryName = "Dataset"
    public static let markdownExtension = SandboxTokens.markdownFileExtension
    public static let jsonExtension = SandboxTokens.jsonFileExtension
    public static let defaultFirstSubAgentIndex: Int = 1

    // MARK: - Канонические имена файлов ресурсов в SystemHarness/Dataset/ (AC-1, AC-2)

    public static let catalogJSONResourceName = "system-harness-catalog"
    public static let orchestratorPromptResourceName = SubagentOrchestrationTokens.orchestratorPromptTemplateName
    public static let explorerPromptResourceName = SubagentOrchestrationTokens.explorerPromptTemplateName
    public static let implementerPromptResourceName = SubagentOrchestrationTokens.implementerPromptTemplateName
    public static let reviewerPromptResourceName = SubagentOrchestrationTokens.reviewerPromptTemplateName
    public static let loopWorkflowResourceName = "system-harness-loop-workflow"
    public static let graphWorkflowResourceName = "system-harness-graph-workflow"
    public static let subagentPromptResourceName = SubagentOrchestrationTokens.fallbackSubagentPromptTemplateName
    public static let decisionPromptResourceName = "system-harness-decision-prompt"
    public static let executionPromptResourceName = "system-harness-execution-prompt"
    public static let toolGuidelinesResourceName = "system-harness-tool-guidelines"
    public static let graphToolGuidelinesResourceName = "system-harness-graph-tool-guidelines"
    public static let skillsIntroResourceName = "system-harness-skills-intro"

    // MARK: - Шаблоны встроенных Slash-команд [SYS] (AC-1)

    public static let planCommandResourceName = "system-harness-cmd-plan"
    public static let grillMeCommandResourceName = "system-harness-cmd-grill-me"
    public static let goalCommandResourceName = "system-harness-cmd-goal"
    public static let compactCommandResourceName = "system-harness-cmd-compact"
    public static let learnCommandResourceName = "system-harness-cmd-learn"

    // MARK: - Идентификаторы встроенных графов топологии (AC-4, AC-5)

    public static let defaultOrchestratorGraphID = "system.harness.graph.orchestrator.default"
    public static let defaultSubagentGraphID = "system.harness.graph.subagent.default"
    public static let declarativeGraphIDPrefix = "system.harness.graph.role."

    // MARK: - Типизированные плейсхолдеры динамических переменных шаблонов (AC-3)

    public static let placeholderOpenDelimiter = "{{"
    public static let maxReadLinesPlaceholder = "{{MAX_READ_LINES}}"
    public static let defaultCommandTimeoutMsPlaceholder = "{{DEFAULT_COMMAND_TIMEOUT_MS}}"
    public static let maxReActIterationsPlaceholder = "{{MAX_REACT_ITERATIONS}}"
    public static let agentBadgePlaceholder = "{{AGENT_BADGE}}"
    public static let agentRoleTitlePlaceholder = "{{AGENT_ROLE_TITLE}}"
    public static let subagentDescriptionPlaceholder = "{{SUBAGENT_DESCRIPTION}}"

    // MARK: - Форматирование секций при компиляции графа промпта и диагностика

    public static let emptyString = ""
    public static let sectionSeparator = "\n\n"
    public static let lineSeparator = AgentToolTokens.newlineString
    public static let fatalBundleLoadPrefix = "Failed to load bundled SystemHarness dataset snapshot from candidates: "
    public static let ruleBlockHeaderPrefix = "### Rule: "
    public static let ruleSourcePrefix = " ("
    public static let ruleSourceSuffix = ")"
    public static let xmlAmpersandRaw = "&"
    public static let xmlAmpersandEscaped = "&amp;"
    public static let xmlLessThanRaw = "<"
    public static let xmlLessThanEscaped = "&lt;"
    public static let xmlGreaterThanRaw = ">"
    public static let xmlGreaterThanEscaped = "&gt;"
    public static let contextIndexTOCInstruction = "  <!-- TABLE OF CONTENTS ONLY: This index lists node IDs and titles only. It does NOT contain relations, contracts, source file paths, or AST line numbers (#L). You MUST call the query_context(node_id, depth, include_ast) tool to inspect any node's contracts, source_files, or AST symbol signatures (#L). NEVER guess or hallucinate #L line numbers. -->"

    /// Базовая таблица подстановки системных числовых констант из `AgentToolTokens` (`100% DRY`).
    public static var defaultSystemTemplateVariables: [String: String] {
        [
            maxReadLinesPlaceholder: String(AgentToolTokens.maxReadLines),
            defaultCommandTimeoutMsPlaceholder: String(AgentToolTokens.defaultCommandTimeoutMs),
            maxReActIterationsPlaceholder: String(AgentToolTokens.maxReActIterations)
        ]
    }
}

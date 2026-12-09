// ABOUTME: SystemHarness/Loader/SystemHarnessTokens.swift
// ROLE: Реестр синтаксических токенов, плейсхолдеров шаблонов и имён ресурсов системного харнеса.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: Реестр имён ресурсов и плейсхолдеров системных шаблонов промптов в SystemHarness.

package import Domain
import Foundation

/// Единый реестр непереводимых токенов модуля `SystemHarness`.
package enum SystemHarnessTokens: Sendable {
    // MARK: - Навигация по ресурсам бандла и папок датасета

    package static let datasetSubdirectoryName = HarnessTokens.datasetSubdirectoryName
    package static let markdownExtension = "md"
    package static let jsonExtension = HarnessTokens.jsonExtension

    // MARK: - Канонические имена файлов ресурсов в SystemHarness/Resources/Dataset/

    package static let catalogJSONResourceName = "system-harness-catalog"
    package static let coordinatorPromptResourceName = SubagentOrchestrationTokens.coordinatorPromptTemplateName
    package static let loopWorkflowResourceName = "system-harness-loop-workflow"
    package static let graphWorkflowResourceName = "system-harness-graph-workflow"
    package static let subagentPromptResourceName = SubagentOrchestrationTokens.fallbackSubagentPromptTemplateName
    package static let decisionPromptResourceName = "system-harness-decision-prompt"
    package static let executionPromptResourceName = "system-harness-execution-prompt"
    package static let toolGuidelinesResourceName = "system-harness-tool-guidelines"
    package static let graphToolGuidelinesResourceName = "system-harness-graph-tool-guidelines"
    package static let skillsIntroResourceName = "system-harness-skills-intro"

    // MARK: - Типизированные плейсхолдеры динамических переменных шаблонов

    package static let maxReadLinesPlaceholder = "{{MAX_READ_LINES}}"
    package static let defaultCommandTimeoutMsPlaceholder = "{{DEFAULT_COMMAND_TIMEOUT_MS}}"
    package static let maxReActIterationsPlaceholder = "{{MAX_REACT_ITERATIONS}}"
    package static let agentBadgePlaceholder = "{{AGENT_BADGE}}"
    package static let agentRoleTitlePlaceholder = "{{AGENT_ROLE_TITLE}}"
    package static let subagentDescriptionPlaceholder = "{{SUBAGENT_DESCRIPTION}}"

    // MARK: - Форматирование секций при компиляции графа промпта и заголовки

    package static let emptyString = ""
    package static let sectionSeparator = AgentToolTokens.paragraphSeparator
    package static let lineSeparator = AgentToolTokens.newlineString
    package static let ruleBlockHeaderPrefix = "### Rule: "
    package static let ruleSourcePrefix = " ("
    package static let ruleSourceSuffix = ")"
    package static let contextIndexTOCInstruction = "  <!-- TABLE OF CONTENTS ONLY: This index lists node IDs and titles only. It does NOT contain relations, contracts, source file paths, or AST line numbers (#L). You MUST call the query_context(node_id, depth, include_ast) tool to inspect any node's contracts, source_files, or AST symbol signatures (#L). NEVER guess or hallucinate #L line numbers. -->"
    package static let defaultBuiltInSlashHeader = "Built-in Slash Commands (/):"
    package static let activeWorkflowPhaseOpenTag = "<active_workflow_phase>"
    package static let activeWorkflowPhaseCloseTag = "</active_workflow_phase>"
    package static let commaSeparator = ", "

    /// Базовая таблица подстановки системных числовых констант.
    package static var defaultSystemTemplateVariables: [String: String] {
        [
            maxReadLinesPlaceholder: String(AgentToolTokens.maxReadLines),
            defaultCommandTimeoutMsPlaceholder: String(AgentToolTokens.defaultCommandTimeoutMs),
            maxReActIterationsPlaceholder: String(AgentToolTokens.maxReActIterations)
        ]
    }

    /// Таблица ролевых плейсхолдеров для рендеринга промптов агентов.
    package static func roleTemplateVariables(
        actorTag: AgentInstanceID,
        roleTitle: String,
        description: String,
        maxReActIterations: Int
    ) -> [String: String] {
        [
            agentBadgePlaceholder: actorTag.displayLabel,
            agentRoleTitlePlaceholder: roleTitle,
            subagentDescriptionPlaceholder: description,
            maxReActIterationsPlaceholder: String(maxReActIterations)
        ]
    }
}

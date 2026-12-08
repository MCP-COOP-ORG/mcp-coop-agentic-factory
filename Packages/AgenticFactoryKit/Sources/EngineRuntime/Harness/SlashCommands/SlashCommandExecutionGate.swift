// ABOUTME: EngineRuntime/Harness/SlashCommands/SlashCommandExecutionGate.swift
// ROLE: Рантайм-перехватчик мутирующих инструментов в режиме Sticky Read-Only и масштабирование бюджета итераций /goal.
// BOUNDARIES: Чистый nonisolated-перечислитель; запрещены мутация списка tools в запросе к LLM (сохранение префиксного KV-кеша) и UI.
// CONTEXT: Применяется AgentToolDispatcher и раннерами выполнения на основании режима, вычисленного в SlashCommandInputParser.

package import Domain
import SystemHarness

/// Константы политики перехвата инструментов `Sticky Read-Only`.
package enum SlashCommandExecutionGateTokens: Sendable {
    package static let minIterationFloor = 1
    package static let maxCapIterations = 60
    package static let readOnlyPolicyBlockedMessagePrefix = "Tool '"
    package static let readOnlyPolicyBlockedMessageSuffix =
        "' is blocked by active Sticky Read-Only Mode (/plan or /grill-me). Modifying files (write_file, edit_file), executing terminal commands (run_command), and delegating execution (delegate_execution) are strictly prohibited in Read-Only mode. Please use only read-only inspection tools (read_file, search_codebase, query_context, consult_decision) and present your structured plan or clarification question to the user."
}

/// Политика детерминированного перехвата вызовов инструментов перед `AgentToolDispatcher` без сброса KV-кэша.
package enum SlashCommandExecutionGate: Sendable {
    package static let maxCapIterations: Int = SlashCommandExecutionGateTokens.maxCapIterations
    package static let decisionReadOnlyContextNotice =
        "[Policy Notice: Sticky Read-Only Mode is active. Direct file mutations and command executions are blocked. Formulate non-destructive architectural trade-offs, clarifications, or questions.]"

    /// Набор стандартных исследовательских и когнитивных инструментов, разрешённых в режиме `Read-Only`.
    package static let allowedStandardReadOnlyToolNames: Set<String> = [
        AgentToolKind.readFile.rawValue,
        AgentToolKind.searchCodebase.rawValue,
        AgentToolKind.queryContext.rawValue,
        AgentToolKind.searchRoleBlueprints.rawValue,
        AgentCognitiveToolKind.consultDecision.rawValue
    ]

    /// Блокирует мутирующие вызовы синтетическим `AgentToolResult(isError: true)`, пропуская чтение и read-only
    /// сабагентов.
    package static func interceptToolCallIfNeeded(
        _ call: AgentToolCall,
        blocksMutatingTools: Bool,
        allowedReadOnlyMCPToolNames: Set<String> = [],
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> AgentToolResult? {
        guard blocksMutatingTools else {
            return nil
        }

        if allowedStandardReadOnlyToolNames.contains(call.toolName) ||
            allowedReadOnlyMCPToolNames.contains(call.toolName) {
            return nil
        }

        if call.toolName == AgentToolTokens.delegateSubagentToolName,
           let args = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) {
            let rawTarget = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.agentParam,
                aliases: ["role_slug", AgentToolTokens.agentIDParam],
                in: args
            )
            if let rawTarget,
               let resolvedSpec = systemHarnessProvider.resolveRoleBlueprint(by: rawTarget),
               !resolvedSpec.filesystemWriteAllowed {
                return nil
            }
        }

        let policyMessage =
            "\(SlashCommandExecutionGateTokens.readOnlyPolicyBlockedMessagePrefix)\(call.toolName)\(SlashCommandExecutionGateTokens.readOnlyPolicyBlockedMessageSuffix)"
        return AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: policyMessage,
            isError: true,
            modifiedRelativePaths: []
        )
    }

    /// Масштабирует базовый лимит шагов цикла `ReAct` или когнитивного графа с верхним предохранителем
    /// `maxCapIterations`.
    package static func scaledLimit(_ baseLimit: Int, multiplier: Int) -> Int {
        let safeBase = max(SlashCommandExecutionGateTokens.minIterationFloor, baseLimit)
        let safeMultiplier = max(SlashCommandTokens.defaultStandardIterationMultiplier, multiplier)
        let scaled = safeBase * safeMultiplier
        return min(maxCapIterations, max(SlashCommandExecutionGateTokens.minIterationFloor, scaled))
    }
}

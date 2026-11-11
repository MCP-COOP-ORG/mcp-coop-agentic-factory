//
//  SlashCommandExecutionGate.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Единый рантайм-гейт изоляции инструментов Sticky Read-Only и масштабирования бюджетов итераций /goal (SDD AC-4, AC-5, AC-8 / 100% DRY / Sendable / Zero Magic)
//

import Foundation

/// Единая политика рантайма для детерминированного перехвата вызовов инструментов в режиме `Sticky Read-Only`
/// и масштабирования лимитов итераций для команды `/goal`.
///
/// **Why & How (Критический инвариант KV-кэша):**
/// Серверный префиксный кэш Контура #1 (`BranchPromptCacheCoordinator`) вычисляет `toolsSignatureHash` от списка
/// объявленных в `LLMChatRequest` схем `tools`. Если бы мы фильтровали схему `tools` на лету при активации `/plan` или `/grill-me`,
/// хэш префикса изменился бы и 100% серверного KV-кэша было бы сброшено.
///
/// Вместо этого схема инструментов отправляется в LLM неизменной, а `SlashCommandExecutionGate`
/// перехватывает попытку вызова мутирующего инструмента непосредственно перед вызовом `AgentToolDispatcher`.
/// Модели возвращается синтетический `AgentToolResult(isError: true)` с пояснением политики `Read-Only`,
/// что позволяет модели продолжить размышление или вернуть план без сброса серверного KV-кэша.
nonisolated public enum SlashCommandExecutionGate: Sendable {

    // MARK: - Константы и токены гейта (Zero Magic)

    public static let maxCapIterations: Int = 60
    public static let decisionReadOnlyContextNotice = "[Policy Notice: Sticky Read-Only Mode is active. Direct file mutations and command executions are blocked. Formulate non-destructive architectural trade-offs, clarifications, or questions.]"

    private enum Tokens {
        static let readOnlyPolicyBlockedMessagePrefix = "Tool '"
        static let readOnlyPolicyBlockedMessageSuffix = "' is blocked by active Sticky Read-Only Mode (/plan or /grill-me). Modifying files (write_file, edit_file), executing terminal commands (run_command), and delegating execution (delegate_execution) are strictly prohibited in Read-Only mode. Please use only read-only inspection tools (read_file, search_codebase, query_context, consult_decision) and present your structured plan or clarification question to the user."
    }

    /// Набор стандартных кодинг- и когнитивных инструментов, разрешённых в режиме `Read-Only` (`AC-4, AC-5`).
    public static let allowedStandardReadOnlyToolNames: Set<String> = [
        AgentToolKind.readFile.rawValue,
        AgentToolKind.searchCodebase.rawValue,
        AgentToolKind.queryContext.rawValue,
        AgentCognitiveToolKind.consultDecision.rawValue
    ]

    // MARK: - Перехват вызовов инструментов (AC-5)

    /// Проверяет допустимость вызова инструмента в текущем ходе.
    ///
    /// - Parameters:
    ///   - call: Запрашиваемый моделью вызов инструмента.
    ///   - blocksMutatingTools: Активен ли флаг блокировки мутирующих инструментов на текущий ход.
    ///   - allowedReadOnlyMCPToolNames: Белый список имен инструментов MCP, помеченных как безопасные для чтения.
    /// - Returns: `nil`, если вызов разрешён; `AgentToolResult(isError: true)`, если вызов заблокирован политикой `Read-Only`.
    public static func interceptToolCallIfNeeded(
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
           let args = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON),
           let rawTarget = args[AgentToolTokens.agentParam] as? String,
           let resolvedSpec = systemHarnessProvider.resolveSubagent(by: rawTarget),
           !resolvedSpec.filesystemWriteAllowed {
            return nil
        }

        let policyMessage = "\(Tokens.readOnlyPolicyBlockedMessagePrefix)\(call.toolName)\(Tokens.readOnlyPolicyBlockedMessageSuffix)"
        return AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: policyMessage,
            isError: true,
            modifiedRelativePaths: []
        )
    }

    // MARK: - Масштабирование бюджета итераций (/goal — AC-8)

    /// Масштабирует базовый лимит шагов цикла `ReAct` или когнитивного графа с применением верхнего предохранителя (`maxCapIterations`).
    public static func scaledLimit(_ baseLimit: Int, multiplier: Int) -> Int {
        let safeBase = max(1, baseLimit)
        let safeMultiplier = max(SlashCommandTokens.defaultStandardIterationMultiplier, multiplier)
        let scaled = safeBase * safeMultiplier
        return min(maxCapIterations, max(1, scaled))
    }
}

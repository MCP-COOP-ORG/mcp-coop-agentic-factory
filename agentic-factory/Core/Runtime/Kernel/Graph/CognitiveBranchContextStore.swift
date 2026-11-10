//
//  CognitiveBranchContextStore.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Изолированное хранилище трёх контекстных веток памяти агента ([THK], [DEC], [EXC]) и форматировщик межузловых пакетов (SDD AC-5, AC-6 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Управляет тремя изолированными ветками диалоговой памяти (`[THK]`, `[DEC]`, `[EXC]`) в рамках сессии агента (`SDD AC-5`).
/// Гарантирует, что тяжёлые дампы файлов из `[EXC]` и черновые рассуждения `[DEC]` остаются в собственных ветках,
/// а в `[THK]` возвращаются только структурированные резюме.
nonisolated public struct CognitiveBranchContextStore: Sendable, Equatable {
    private enum Tokens {
        static let questionHeader = "Question: "
        static let optionsHeader = "\nOptions: "
        static let contextHeader = "\nContext: "
        static let taskSpecHeader = "Task Specification:\n"
        static let targetFilesHeader = "\nTarget Files: "
        static let verificationHeader = "\nVerification Command: "
        static let modifiedFilesHeader = "\nModified Files: "
        static let commaSeparator = ", "
    }

    private var messagesByModule: [AgentModelModuleKind: [LLMChatMessage]]

    public init(
        thinkingMessages: [LLMChatMessage] = [],
        priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]] = [:]
    ) {
        var map = priorBranchHistories
        map[.thinking] = thinkingMessages
        if map[.decision] == nil { map[.decision] = [] }
        if map[.execution] == nil { map[.execution] = [] }
        self.messagesByModule = map
    }

    /// Возвращает текущую историю сообщений для указанной когнитивной ветки (`[THK]`, `[DEC]`, `[EXC]`).
    public func messages(for module: AgentModelModuleKind) -> [LLMChatMessage] {
        messagesByModule[module] ?? []
    }

    /// Дописывает сообщение в указанную когнитивную ветку.
    public mutating func append(_ message: LLMChatMessage, to module: AgentModelModuleKind) {
        messagesByModule[module, default: []].append(message)
    }

    /// Дописывает пару запрос/ответ (`[THK] -> [DEC]` или `[THK] -> [EXC]`) в изолированную ветку узла.
    public mutating func appendBranchExchange(
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String
    ) {
        append(LLMChatMessage(role: .user, content: requestText), to: module)
        append(LLMChatMessage(role: .agent, content: responseText), to: module)
    }

    /// Вычисляет количество токенов в остальных когнитивных ветках, которые были отсечены изоляцией от `activeModule` (Контур #2 — `SDD con-runtime-agent-caching AC-3`).
    public func isolatedSavedTokens(excluding activeModule: AgentModelModuleKind) -> Int {
        var total = 0
        for (module, branchMessages) in messagesByModule where module != activeModule {
            for message in branchMessages {
                total += HarnessRuleParser.estimateTokens(for: message.content)
            }
        }
        return total
    }

    // MARK: - Детерминированное форматирование пакетов делегирования и парсинг ответов (Zero Magic)

    /// Формирует текст запроса для ветки `[DEC]` из аргументов `consult_decision`.
    public static func formatDecisionPrompt(from args: ConsultDecisionToolArguments) -> String {
        var result = "\(Tokens.questionHeader)\(args.question)"
        if let options = args.options.trimmedNonEmpty {
            result += "\(Tokens.optionsHeader)\(options)"
        }
        if let context = args.contextSummary.trimmedNonEmpty {
            result += "\(Tokens.contextHeader)\(context)"
        }
        return result
    }

    /// Парсит текстовый ответ модели `[DEC]` в типизированный вердикт `ConsultDecisionVerdict` (`RESOLVED:` vs `ESCALATE_TO_USER:`).
    public static func parseDecisionVerdict(from rawText: String) -> ConsultDecisionVerdict {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let escalated = extractPayload(afterPrefix: AgentToolTokens.decisionEscalateToUserPrefix, in: trimmed) {
            return ConsultDecisionVerdict(resolution: .escalateToUser, answer: escalated)
        }
        if let resolved = extractPayload(afterPrefix: AgentToolTokens.decisionResolvedPrefix, in: trimmed) {
            return ConsultDecisionVerdict(resolution: .resolved, answer: resolved)
        }
        return ConsultDecisionVerdict(resolution: .resolved, answer: trimmed)
    }

    /// Формирует текст технического задания для ветки `[EXC]` из аргументов `delegate_execution`.
    public static func formatExecutionPrompt(from args: DelegateExecutionToolArguments) -> String {
        var result = "\(Tokens.taskSpecHeader)\(args.taskSpecification)"
        if let files = args.targetFiles.trimmedNonEmpty {
            result += "\(Tokens.targetFilesHeader)\(files)"
        }
        if let command = args.verificationCommand?.trimmedNonEmpty {
            result += "\(Tokens.verificationHeader)\(command)"
        }
        return result
    }

    /// Парсит финальный текстовый ответ узла `[EXC]` и список изменённых файлов в отчёт `DelegateExecutionReport`.
    public static func parseExecutionReport(
        from rawText: String,
        modifiedFiles: [String]
    ) -> DelegateExecutionReport {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let blockerSummary = extractPayload(afterPrefix: AgentToolTokens.executionArchitecturalBlockerPrefix, in: trimmed) {
            return DelegateExecutionReport(
                status: .architecturalBlocker,
                summary: blockerSummary,
                modifiedFiles: modifiedFiles
            )
        }
        return DelegateExecutionReport(
            status: .completed,
            summary: trimmed,
            modifiedFiles: modifiedFiles
        )
    }

    /// Форматирует компактный ответ инструмента `delegate_execution` для возврата в ветку `[THK]`.
    public static func formatExecutionReportForThinking(_ report: DelegateExecutionReport) -> String {
        let bracketedStatus = InfoTileSyntaxTokens.formatBracketedCode(report.status.rawValue.uppercased())
        var text = "\(bracketedStatus) \(report.summary)"
        if !report.modifiedFiles.isEmpty {
            text += "\(Tokens.modifiedFilesHeader)\(report.modifiedFiles.joined(separator: Tokens.commaSeparator))"
        }
        return text
    }

    private static func extractPayload(afterPrefix prefix: String, in trimmedText: String) -> String? {
        guard trimmedText.hasPrefix(prefix) else {
            return nil
        }
        let body = String(trimmedText.dropFirst(prefix.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? trimmedText : body
    }
}

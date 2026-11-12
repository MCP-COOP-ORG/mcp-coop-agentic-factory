//
//  CognitiveBranchContextStore.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Изолированное хранилище диалоговых веток памяти ([THK], [EXC]), гарантия 100% безконтекстности [DEC] и детерминированный форматировщик межузловых пакетов Decisions API (SDD con-runtime-decisions-api AC-2, AC-3, AC-4 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Управляет изолированными ветками диалоговой памяти (`[THK]`, `[EXC]`) в рамках сессии агента
/// и гарантирует `100%` отсутствие накопления истории чата в негенеративном модуле `[DEC]` (`SDD con-runtime-decisions-api AC-2`).
nonisolated public struct CognitiveBranchContextStore: Sendable, Equatable {
    private enum Tokens {
        static let decisionInvariantsOpenTag = "<decision_invariants>"
        static let decisionInvariantsCloseTag = "</decision_invariants>"
        static let consultationContextOpenTag = "<consultation_context>"
        static let consultationContextCloseTag = "</consultation_context>"
        static let emptyConsultationContextPlaceholder = "(no explicit consultation context provided)"
        static let sectionSeparator = "\n\n"
        static let newline = "\n"

        static let timelineContextPrefix = "Context: "
        static let timelineEscalationPrefix = "Escalation Question: "
        static let timelineQuestionsHeader = "Questions:"
        static let timelineQuestionBulletPrefix = "- ["
        static let timelineQuestionBracketClose = "] "
        static let timelineColonSpace = ": "
        static let timelineChoiceOptionsPrefix = " (options: "
        static let timelineRubricPrefix = " (rubric: "
        static let timelineParenClose = ")"
        static let timelineRubricSeparator = " | "

        static let verdictHeader = "[DEC] Calibrated Decisions Verdict:"
        static let verdictBulletPrefix = "- "
        static let verdictSelectedLabel = "selected="
        static let verdictProbabilityLabel = "probability="
        static let verdictExpectedScoreLabel = "expected_score="
        static let verdictConfidenceLabel = "confidence="
        static let verdictProbabilitiesLabel = "probabilities={"
        static let verdictLegendLabel = "legend=["
        static let verdictBraceClose = "}"
        static let verdictBracketClose = "]"
        static let verdictDetailOpen = " ("
        static let verdictDetailClose = ")"
        static let keyValueSeparator = "="
        static let commaSeparator = ", "
        static let semicolonSeparator = "; "
        static let defaultNeutralProbability = 1.0

        static let taskSpecHeader = "Task Specification:\n"
        static let targetFilesHeader = "\nTarget Files: "
        static let verificationHeader = "\nVerification Command: "
        static let modifiedFilesHeader = "\nModified Files: "
    }

    private var messagesByModule: [AgentModelModuleKind: [LLMChatMessage]]

    public init(
        thinkingMessages: [LLMChatMessage] = [],
        priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]] = [:]
    ) {
        var map: [AgentModelModuleKind: [LLMChatMessage]] = [:]
        map[.thinking] = thinkingMessages
        map[.execution] = priorBranchHistories[.execution] ?? []
        self.messagesByModule = map
    }

    /// Возвращает текущую историю сообщений для указанной когнитивной ветки (`.decision` всегда возвращает `[]` — `AC-2`).
    public func messages(for module: AgentModelModuleKind) -> [LLMChatMessage] {
        guard module != .decision else { return [] }
        return messagesByModule[module] ?? []
    }

    /// Дописывает сообщение в указанную когнитивную ветку (для `.decision` является no-op — `AC-2`).
    public mutating func append(_ message: LLMChatMessage, to module: AgentModelModuleKind) {
        guard module != .decision else { return }
        messagesByModule[module, default: []].append(message)
    }

    /// Дописывает пару запрос/ответ в изолированную ветку узла (для `.decision` является no-op — `AC-2`).
    public mutating func appendBranchExchange(
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String
    ) {
        guard module != .decision else { return }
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

    // MARK: - Детерминированное форматирование состояния, таймлайна и вердиктов [DEC] (AC-3, AC-4 / Zero Magic)

    /// Компилирует безконтекстный текстовый стейт `input`/`state` для негенеративного `Decisions API` (`AC-3`).
    public static func formatDecisionInputState(
        decisionSystemPrompt: String?,
        arguments: ConsultDecisionToolArguments,
        isReadOnlyMode: Bool = false
    ) -> String {
        var sections: [String] = []
        if let systemPrompt = decisionSystemPrompt?.trimmedNonEmpty {
            sections.append(
                "\(Tokens.decisionInvariantsOpenTag)\(Tokens.newline)\(systemPrompt)\(Tokens.newline)\(Tokens.decisionInvariantsCloseTag)"
            )
        }
        let contextBody = arguments.contextSummary.trimmedNonEmpty ?? Tokens.emptyConsultationContextPlaceholder
        sections.append(
            "\(Tokens.consultationContextOpenTag)\(Tokens.newline)\(contextBody)\(Tokens.newline)\(Tokens.consultationContextCloseTag)"
        )
        if isReadOnlyMode {
            sections.append(SlashCommandExecutionGate.decisionReadOnlyContextNotice)
        }
        return sections.joined(separator: Tokens.sectionSeparator)
    }

    /// Формирует компактный заголовок `targetLabel` и читаемое резюме запрошенных вопросов для шага `.cognitiveNode(.decision)` в таймлайне (`AC-3`, `AC-4`).
    public static func formatDecisionTimelineSummary(
        from arguments: ConsultDecisionToolArguments
    ) -> (targetLabel: String, detailPrompt: String) {
        let rawTarget = arguments.questionOrder.first?.trimmedNonEmpty
            ?? arguments.contextSummary.trimmedNonEmpty
            ?? AgentCognitiveToolKind.consultDecision.rawValue
        let targetLabel = String(rawTarget.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))

        var lines: [String] = []
        if let context = arguments.contextSummary.trimmedNonEmpty {
            lines.append("\(Tokens.timelineContextPrefix)\(context)")
        }
        if let escalation = arguments.escalationQuestion?.trimmedNonEmpty {
            lines.append("\(Tokens.timelineEscalationPrefix)\(escalation)")
        }
        lines.append(Tokens.timelineQuestionsHeader)
        for key in arguments.questionOrder {
            guard let payload = arguments.questions[key] else { continue }
            var line = "\(Tokens.timelineQuestionBulletPrefix)\(payload.primitiveType)\(Tokens.timelineQuestionBracketClose)\(key)\(Tokens.timelineColonSpace)\(payload.instructions)"
            switch payload {
            case .noul:
                break
            case let .choice(_, criteria) where !criteria.isEmpty:
                let formattedCriteria = criteria.keys.sorted().compactMap { optKey in
                    criteria[optKey].map { "\(optKey)\(Tokens.timelineColonSpace)\($0)" }
                }.joined(separator: Tokens.semicolonSeparator)
                line += "\(Tokens.timelineChoiceOptionsPrefix)\(formattedCriteria)\(Tokens.timelineParenClose)"
            case let .score(_, criteria) where !criteria.isEmpty:
                line += "\(Tokens.timelineRubricPrefix)\(criteria.joined(separator: Tokens.timelineRubricSeparator))\(Tokens.timelineParenClose)"
            case .choice, .score:
                break
            }
            lines.append(line)
        }

        return (targetLabel: targetLabel, detailPrompt: lines.joined(separator: Tokens.newline))
    }

    /// Оценивает калиброванные вероятности ответа `Decisions API` по порогам `Short-Circuit` (`AC-4`) и форматирует детерминированный вердикт `ConsultDecisionVerdict`.
    public static func evaluateAndFormatDecisionVerdict(
        arguments: ConsultDecisionToolArguments,
        response: LLMDecisionsResponse
    ) -> ConsultDecisionVerdict {
        let canResolveProb: Double = if case let .noul(probability, _) = response.answers[DecisionsAPITokens.systemCanResolveQuestionKey] {
            probability
        } else {
            Tokens.defaultNeutralProbability
        }

        var minChoiceConfidence = Tokens.defaultNeutralProbability
        for key in arguments.questionOrder where key != DecisionsAPITokens.systemCanResolveQuestionKey {
            guard case .choice = arguments.questions[key] else { continue }
            if case let .choice(_, _, confidence) = response.answers[key] {
                minChoiceConfidence = min(minChoiceConfidence, confidence)
            }
        }

        let shouldTriggerShortCircuit = (canResolveProb < DecisionsAPITokens.canResolveProbabilityThreshold)
            || (minChoiceConfidence < DecisionsAPITokens.choiceConfidenceEscalationThreshold)
        if shouldTriggerShortCircuit, let escalation = arguments.escalationQuestion?.trimmedNonEmpty {
            return ConsultDecisionVerdict(resolution: .escalateToUser, answer: escalation)
        }

        var orderedKeys: [String] = []
        for key in arguments.questionOrder where response.answers[key] != nil && !orderedKeys.contains(key) {
            orderedKeys.append(key)
        }
        for key in response.answers.keys.sorted() where key != DecisionsAPITokens.systemCanResolveQuestionKey && !orderedKeys.contains(key) {
            orderedKeys.append(key)
        }
        if response.answers[DecisionsAPITokens.systemCanResolveQuestionKey] != nil,
           !orderedKeys.contains(DecisionsAPITokens.systemCanResolveQuestionKey) {
            orderedKeys.append(DecisionsAPITokens.systemCanResolveQuestionKey)
        }

        var summaryLines: [String] = [Tokens.verdictHeader]
        for key in orderedKeys {
            guard let answer = response.answers[key] else { continue }
            summaryLines.append(formatSingleAnswerLine(key: key, answer: answer))
        }
        return ConsultDecisionVerdict(
            resolution: .resolved,
            answer: summaryLines.joined(separator: Tokens.newline)
        )
    }

    private static func formatSingleAnswerLine(key: String, answer: LLMDecisionAnswerPayload) -> String {
        switch answer {
        case let .choice(selected, probabilities, confidence):
            let probsText = formatSortedProbabilities(probabilities)
            return "\(Tokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.choice)]\(Tokens.timelineColonSpace)\(Tokens.verdictSelectedLabel)\(selected)\(Tokens.verdictDetailOpen)\(Tokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(Tokens.commaSeparator)\(Tokens.verdictProbabilitiesLabel)\(probsText)\(Tokens.verdictBraceClose)\(Tokens.verdictDetailClose)"

        case let .noul(probability, confidence):
            return "\(Tokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.noul)]\(Tokens.timelineColonSpace)\(Tokens.verdictProbabilityLabel)\(DecisionsAPITokens.formatProbability(probability))\(Tokens.verdictDetailOpen)\(Tokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(Tokens.verdictDetailClose)"

        case let .score(expectedScore, probabilities, legend, confidence):
            let probsText = formatSortedProbabilities(probabilities)
            let legendSegment = legend.isEmpty
                ? ""
                : "\(Tokens.commaSeparator)\(Tokens.verdictLegendLabel)\(legend.joined(separator: Tokens.commaSeparator))\(Tokens.verdictBracketClose)"
            return "\(Tokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.score)]\(Tokens.timelineColonSpace)\(Tokens.verdictExpectedScoreLabel)\(DecisionsAPITokens.formatProbability(expectedScore))\(Tokens.verdictDetailOpen)\(Tokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(Tokens.commaSeparator)\(Tokens.verdictProbabilitiesLabel)\(probsText)\(Tokens.verdictBraceClose)\(legendSegment)\(Tokens.verdictDetailClose)"
        }
    }

    private static func formatSortedProbabilities(_ probabilities: [String: Double]) -> String {
        probabilities
            .sorted { lhs, rhs in
                if lhs.value != rhs.value {
                    return lhs.value > rhs.value
                }
                return lhs.key < rhs.key
            }
            .map { "\($0.key)\(Tokens.keyValueSeparator)\(DecisionsAPITokens.formatProbability($0.value))" }
            .joined(separator: Tokens.commaSeparator)
    }

    // MARK: - Детерминированное форматирование пакетов делегирования и парсинг ответов [EXC] (Zero Magic)

    /// Декодирует JSON-аргументы инструмента `delegate_execution` в типизированный `DelegateExecutionToolArguments`.
    public static func decodeExecutionArguments(from json: String) -> DelegateExecutionToolArguments {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: json) else {
            return DelegateExecutionToolArguments(taskSpecification: json)
        }
        let spec = (dict[AgentToolTokens.taskSpecificationParam] as? String)?.trimmedNonEmpty ?? json
        let targetFiles = (dict[AgentToolTokens.targetFilesParam] as? String) ?? ""
        let verificationCommand = (dict[AgentToolTokens.verificationCommandParam] as? String)?.trimmedNonEmpty
        return DelegateExecutionToolArguments(
            taskSpecification: spec,
            targetFiles: targetFiles,
            verificationCommand: verificationCommand
        )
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

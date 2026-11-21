// ABOUTME: EngineRuntime/Execution/Runners/CognitiveBranchContextStore.swift
// ROLE: Изолированное хранилище диалоговых веток ([THK], [EXC]), гарантия 100% безконтекстности [DEC] и форматирование пакетов межузлового обмена.
// BOUNDARIES: Запрещено добавлять сетевые вызовы, файловый I/O, UI-зависимости (@MainActor, AppStrings) или хранение истории чата для узла .decision.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
import CommonFoundation
import Foundation
import SystemHarness

/// Типизированные токены форматирования межузловых пакетов `[THK] ⇄ [DEC] → [EXC]` (`Zero-Hardcode`).
package enum CognitiveBranchTokens: Sendable {
    package static let decisionInvariantsOpenTag = "<decision_invariants>"
    package static let decisionInvariantsCloseTag = "</decision_invariants>"
    package static let consultationContextOpenTag = "<consultation_context>"
    package static let consultationContextCloseTag = "</consultation_context>"
    package static let emptyConsultationContextPlaceholder = "(no explicit consultation context provided)"
    package static let sectionSeparator = "\n\n"
    package static let newline = "\n"

    package static let timelineContextPrefix = "Context: "
    package static let timelineEscalationPrefix = "Escalation Question: "
    package static let timelineQuestionsHeader = "Questions:"
    package static let timelineQuestionBulletPrefix = "- ["
    package static let timelineQuestionBracketClose = "] "
    package static let timelineColonSpace = ": "
    package static let timelineChoiceOptionsPrefix = " (options: "
    package static let timelineRubricPrefix = " (rubric: "
    package static let timelineParenClose = ")"
    package static let timelineRubricSeparator = " | "

    package static let verdictHeader = "[DEC] Calibrated Decisions Verdict:"
    package static let verdictBulletPrefix = "- "
    package static let verdictSelectedLabel = "selected="
    package static let verdictProbabilityLabel = "probability="
    package static let verdictExpectedScoreLabel = "expected_score="
    package static let verdictConfidenceLabel = "confidence="
    package static let verdictProbabilitiesLabel = "probabilities={"
    package static let verdictLegendLabel = "legend=["
    package static let verdictBraceClose = "}"
    package static let verdictBracketClose = "]"
    package static let verdictDetailOpen = " ("
    package static let verdictDetailClose = ")"
    package static let keyValueSeparator = "="
    package static let commaSeparator = ", "
    package static let semicolonSeparator = "; "
    package static let defaultNeutralProbability = 1.0

    package static let taskSpecHeader = "Task Specification:\n"
    package static let targetFilesHeader = "\nTarget Files: "
    package static let verificationHeader = "\nVerification Command: "
    package static let modifiedFilesHeader = "\nModified Files: "
}

extension ConversationAgentStepItem {
    /// Единый фабричный построитель шага когнитивного узла `.cognitiveNode(module)` для таймлайна сессии (`100% DRY`).
    static func makeCognitiveNodeStep(
        id: UUID = UUID(),
        module: AgentModelModuleKind,
        targetLabel: String? = nil,
        durationMilliseconds: Int? = nil,
        status: ConversationStepExecutionStatus = .running,
        detailContent: String? = nil
    ) -> ConversationAgentStepItem {
        ConversationAgentStepItem(
            id: id,
            kind: .cognitiveNode(module),
            title: module.bracketedBadge,
            targetLabel: targetLabel,
            durationMilliseconds: durationMilliseconds,
            status: status,
            detailContent: detailContent
        )
    }
}

/// Управляет изолированными ветками диалоговой памяти (`[THK]`, `[EXC]`) в рамках сессии агента
/// и гарантирует `100%` отсутствие накопления истории чата в негенеративном модуле `[DEC]`.
package struct CognitiveBranchContextStore: Sendable, Equatable {
    private var messagesByModule: [AgentModelModuleKind: [LLMChatMessage]]

    package init(
        thinkingMessages: [LLMChatMessage] = [],
        priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]] = [:]
    ) {
        var map: [AgentModelModuleKind: [LLMChatMessage]] = [:]
        map[.thinking] = thinkingMessages
        map[.execution] = priorBranchHistories[.execution] ?? []
        self.messagesByModule = map
    }

    /// Возвращает текущую историю сообщений для указанной когнитивной ветки (`.decision` всегда возвращает `[]`).
    package func messages(for module: AgentModelModuleKind) -> [LLMChatMessage] {
        guard module != .decision else { return [] }
        return messagesByModule[module] ?? []
    }

    /// Дописывает сообщение в указанную когнитивную ветку (для `.decision` является no-op).
    package mutating func append(_ message: LLMChatMessage, to module: AgentModelModuleKind) {
        guard module != .decision else { return }
        messagesByModule[module, default: []].append(message)
    }

    /// Дописывает пару запрос/ответ в изолированную ветку узла (для `.decision` является no-op).
    package mutating func appendBranchExchange(
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String
    ) {
        guard module != .decision else { return }
        append(LLMChatMessage(role: .user, content: requestText), to: module)
        append(LLMChatMessage(role: .agent, content: responseText), to: module)
    }

    /// Вычисляет количество токенов в остальных когнитивных ветках, которые были отсечены изоляцией от `activeModule`
    /// (Контур #2).
    package func isolatedSavedTokens(excluding activeModule: AgentModelModuleKind) -> Int {
        var total = 0
        for (module, branchMessages) in messagesByModule where module != activeModule {
            for message in branchMessages {
                total += HarnessRuleParser.estimateTokens(for: message.content)
            }
        }
        return total
    }

    /// Компилирует безконтекстный текстовый стейт `input` для негенеративного `Decisions API`.
    package static func formatDecisionInputState(
        decisionSystemPrompt: String?,
        arguments: ConsultDecisionToolArguments,
        isReadOnlyMode: Bool = false
    ) -> String {
        var sections: [String] = []
        if let systemPrompt = decisionSystemPrompt?.trimmedNonEmpty {
            sections.append(
                "\(CognitiveBranchTokens.decisionInvariantsOpenTag)\(CognitiveBranchTokens.newline)\(systemPrompt)\(CognitiveBranchTokens.newline)\(CognitiveBranchTokens.decisionInvariantsCloseTag)"
            )
        }
        let contextBody = arguments.contextSummary.trimmedNonEmpty ?? CognitiveBranchTokens
            .emptyConsultationContextPlaceholder
        sections.append(
            "\(CognitiveBranchTokens.consultationContextOpenTag)\(CognitiveBranchTokens.newline)\(contextBody)\(CognitiveBranchTokens.newline)\(CognitiveBranchTokens.consultationContextCloseTag)"
        )
        if isReadOnlyMode {
            sections.append(SlashCommandExecutionGate.decisionReadOnlyContextNotice)
        }
        return sections.joined(separator: CognitiveBranchTokens.sectionSeparator)
    }

    /// Формирует компактный `targetLabel` и текстовое резюме вопросов для шага `.cognitiveNode(.decision)` в таймлайне.
    package static func formatDecisionTimelineSummary(
        from arguments: ConsultDecisionToolArguments
    ) -> (targetLabel: String, detailPrompt: String) {
        let rawTarget = arguments.questionOrder.first?.trimmedNonEmpty
            ?? arguments.contextSummary.trimmedNonEmpty
            ?? AgentCognitiveToolKind.consultDecision.rawValue
        let targetLabel = String(rawTarget.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))

        var lines: [String] = []
        if let context = arguments.contextSummary.trimmedNonEmpty {
            lines.append("\(CognitiveBranchTokens.timelineContextPrefix)\(context)")
        }
        if let escalation = arguments.escalationQuestion?.trimmedNonEmpty {
            lines.append("\(CognitiveBranchTokens.timelineEscalationPrefix)\(escalation)")
        }
        lines.append(CognitiveBranchTokens.timelineQuestionsHeader)
        for key in arguments.questionOrder {
            guard let payload = arguments.questions[key] else { continue }
            var line = "\(CognitiveBranchTokens.timelineQuestionBulletPrefix)\(payload.primitiveType)\(CognitiveBranchTokens.timelineQuestionBracketClose)\(key)\(CognitiveBranchTokens.timelineColonSpace)\(payload.instructions)"
            switch payload {
            case .noul:
                break
            case let .choice(_, criteria) where !criteria.isEmpty:
                let formattedCriteria = criteria.keys.sorted().compactMap { optKey in
                    criteria[optKey].map { "\(optKey)\(CognitiveBranchTokens.timelineColonSpace)\($0)" }
                }.joined(separator: CognitiveBranchTokens.semicolonSeparator)
                line += "\(CognitiveBranchTokens.timelineChoiceOptionsPrefix)\(formattedCriteria)\(CognitiveBranchTokens.timelineParenClose)"
            case let .score(_, criteria) where !criteria.isEmpty:
                line += "\(CognitiveBranchTokens.timelineRubricPrefix)\(criteria.joined(separator: CognitiveBranchTokens.timelineRubricSeparator))\(CognitiveBranchTokens.timelineParenClose)"
            case .choice, .score:
                break
            }
            lines.append(line)
        }

        return (targetLabel: targetLabel, detailPrompt: lines.joined(separator: CognitiveBranchTokens.newline))
    }

    /// Оценивает калиброванные вероятности ответа `Decisions API` по порогам `Short-Circuit` и строит вердикт
    /// `ConsultDecisionVerdict`.
    package static func evaluateAndFormatDecisionVerdict(
        arguments: ConsultDecisionToolArguments,
        response: LLMDecisionsResponse
    ) -> ConsultDecisionVerdict {
        let canResolveProb: Double = if case let .noul(probability, _) = response
            .answers[DecisionsAPITokens.systemCanResolveQuestionKey] {
            probability
        } else {
            CognitiveBranchTokens.defaultNeutralProbability
        }

        var minChoiceConfidence = CognitiveBranchTokens.defaultNeutralProbability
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
        for key in response.answers.keys.sorted()
            where key != DecisionsAPITokens.systemCanResolveQuestionKey && !orderedKeys.contains(key) {
            orderedKeys.append(key)
        }
        if response.answers[DecisionsAPITokens.systemCanResolveQuestionKey] != nil,
           !orderedKeys.contains(DecisionsAPITokens.systemCanResolveQuestionKey) {
            orderedKeys.append(DecisionsAPITokens.systemCanResolveQuestionKey)
        }

        var summaryLines: [String] = [CognitiveBranchTokens.verdictHeader]
        for key in orderedKeys {
            guard let answer = response.answers[key] else { continue }
            summaryLines.append(formatSingleAnswerLine(key: key, answer: answer))
        }
        return ConsultDecisionVerdict(
            resolution: .resolved,
            answer: summaryLines.joined(separator: CognitiveBranchTokens.newline)
        )
    }

    /// Декодирует JSON-аргументы инструмента `delegate_execution` в типизированный `DelegateExecutionToolArguments`.
    package static func decodeExecutionArguments(from json: String) -> DelegateExecutionToolArguments {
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
    package static func formatExecutionPrompt(from args: DelegateExecutionToolArguments) -> String {
        var result = "\(CognitiveBranchTokens.taskSpecHeader)\(args.taskSpecification)"
        if let files = args.targetFiles.trimmedNonEmpty {
            result += "\(CognitiveBranchTokens.targetFilesHeader)\(files)"
        }
        if let command = args.verificationCommand?.trimmedNonEmpty {
            result += "\(CognitiveBranchTokens.verificationHeader)\(command)"
        }
        return result
    }

    /// Парсит финальный текстовый ответ узла `[EXC]` и список изменённых файлов в отчёт `DelegateExecutionReport`.
    package static func parseExecutionReport(
        from rawText: String,
        modifiedFiles: [String]
    ) -> DelegateExecutionReport {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let blockerSummary = extractPayload(
            afterPrefix: AgentToolTokens.executionArchitecturalBlockerPrefix,
            in: trimmed
        ) {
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
    package static func formatExecutionReportForThinking(_ report: DelegateExecutionReport) -> String {
        let bracketedStatus = InfoTileSyntaxTokens.formatBracketedCode(report.status.rawValue.uppercased())
        var text = "\(bracketedStatus) \(report.summary)"
        if !report.modifiedFiles.isEmpty {
            text += "\(CognitiveBranchTokens.modifiedFilesHeader)\(report.modifiedFiles.joined(separator: CognitiveBranchTokens.commaSeparator))"
        }
        return text
    }

    private static func formatSingleAnswerLine(key: String, answer: LLMDecisionAnswerPayload) -> String {
        switch answer {
        case let .choice(selected, probabilities, confidence):
            let probsText = formatSortedProbabilities(probabilities)
            return "\(CognitiveBranchTokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.choice)]\(CognitiveBranchTokens.timelineColonSpace)\(CognitiveBranchTokens.verdictSelectedLabel)\(selected)\(CognitiveBranchTokens.verdictDetailOpen)\(CognitiveBranchTokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(CognitiveBranchTokens.commaSeparator)\(CognitiveBranchTokens.verdictProbabilitiesLabel)\(probsText)\(CognitiveBranchTokens.verdictBraceClose)\(CognitiveBranchTokens.verdictDetailClose)"

        case let .noul(probability, confidence):
            return "\(CognitiveBranchTokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.noul)]\(CognitiveBranchTokens.timelineColonSpace)\(CognitiveBranchTokens.verdictProbabilityLabel)\(DecisionsAPITokens.formatProbability(probability))\(CognitiveBranchTokens.verdictDetailOpen)\(CognitiveBranchTokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(CognitiveBranchTokens.verdictDetailClose)"

        case let .score(expectedScore, probabilities, legend, confidence):
            let probsText = formatSortedProbabilities(probabilities)
            let legendSegment = legend.isEmpty
                ? ""
                : "\(CognitiveBranchTokens.commaSeparator)\(CognitiveBranchTokens.verdictLegendLabel)\(legend.joined(separator: CognitiveBranchTokens.commaSeparator))\(CognitiveBranchTokens.verdictBracketClose)"
            return "\(CognitiveBranchTokens.verdictBulletPrefix)\(key) [\(DecisionsAPITokens.score)]\(CognitiveBranchTokens.timelineColonSpace)\(CognitiveBranchTokens.verdictExpectedScoreLabel)\(DecisionsAPITokens.formatProbability(expectedScore))\(CognitiveBranchTokens.verdictDetailOpen)\(CognitiveBranchTokens.verdictConfidenceLabel)\(DecisionsAPITokens.formatProbability(confidence))\(CognitiveBranchTokens.commaSeparator)\(CognitiveBranchTokens.verdictProbabilitiesLabel)\(probsText)\(CognitiveBranchTokens.verdictBraceClose)\(legendSegment)\(CognitiveBranchTokens.verdictDetailClose)"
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
            .map {
                "\($0.key)\(CognitiveBranchTokens.keyValueSeparator)\(DecisionsAPITokens.formatProbability($0.value))"
            }
            .joined(separator: CognitiveBranchTokens.commaSeparator)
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

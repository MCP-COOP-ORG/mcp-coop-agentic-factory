//
//  SlashCommandOutputExtractor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Детерминированный экстрактор структурированных ответов модели: карточки вопросов /grill-me, черновики /learn и флаг плана Proceed (SDD AC-6, AC-7, AC-9 / Sendable / DRY / Zero Magic)
//

import Foundation

/// Результат извлечения структурированных артефактов из ответа ассистента (`AC-6, AC-7, AC-9`).
nonisolated public struct SlashCommandExtractedOutput: Sendable, Equatable {
    /// Очищенный от сырых XML-тегов Markdown-текст ответа ассистента для отображения в пузыре диалога.
    public let cleanedMarkdownText: String
    /// Декодированная модель интерактивного вопроса `/grill-me` (если модель вернула `<grill_me_question>`).
    public let grillQuestion: InteractiveGrillQuestionPayload?
    /// Декодированный черновик сохранения навыка или правила `/learn` (если модель вернула `<harness_learn_proposal>`).
    public let learnProposal: HarnessLearnProposal?
    /// Флаг наличия готового многострочного плана, позволяющий отобразить кнопку «Реализовать план» (`Proceed`) (`AC-7`).
    public let hasActionablePlan: Bool

    public init(
        cleanedMarkdownText: String,
        grillQuestion: InteractiveGrillQuestionPayload?,
        learnProposal: HarnessLearnProposal?,
        hasActionablePlan: Bool
    ) {
        self.cleanedMarkdownText = cleanedMarkdownText
        self.grillQuestion = grillQuestion
        self.learnProposal = learnProposal
        self.hasActionablePlan = hasActionablePlan
    }
}

/// Детерминированный парсер ответов языковой модели для извлечения структурированных XML/JSON артефактов
/// и очистки видимого Markdown-текста от технических конвертов.
///
/// **Why & How:**
/// В режимах `/grill-me` и `/learn` модель выдает структурированные данные внутри XML-тегов:
/// `<grill_me_question>` и `<harness_learn_proposal>`.
/// Экстрактор:
/// 1. Извлекает тело JSON из тегов, устойчиво очищая Markdown-ограждения кодовых блоков (```` ```json ````).
/// 2. Гарантирует инвариант `AC-6`: если ни один вариант ответа не помечен `isRecommended`, первый вариант помечается рекомендованным.
/// 3. Удаляет служебные XML-блоки из основного Markdown-текста ответа, чтобы избежать визуального шума в таймлайне.
/// 4. Детектирует завершенный план `/plan` для активации кнопки `Proceed` в карточке хода.
nonisolated public struct SlashCommandOutputExtractor: Sendable {

    private enum Tokens {
        static let minPlanCharacterCount = 40
        static let codeFencePrefix = "```"
        static let jsonFenceKeyword = "json"
        static let newlineString = "\n"
        static let maxConsecutiveNewlines = 2
    }

    public init() {}

    // MARK: - Публичный интерфейс экстрактора

    /// Извлекает структурированные данные из сырого текста ответа ассистента.
    public func extract(
        from rawAssistantText: String,
        activeStickyMode: SessionStickySlashMode? = nil,
        explicitSlashKind: BuiltInSlashCommandKind? = nil,
        isPlanArtifactPresent: Bool = false
    ) -> SlashCommandExtractedOutput {
        Self.extract(
            from: rawAssistantText,
            activeStickyMode: activeStickyMode,
            explicitSlashKind: explicitSlashKind,
            isPlanArtifactPresent: isPlanArtifactPresent
        )
    }

    /// Статический метод извлечения структурированных данных (`100% DRY` для тестов и компонентов UI).
    public static func extract(
        from rawAssistantText: String,
        activeStickyMode: SessionStickySlashMode? = nil,
        explicitSlashKind: BuiltInSlashCommandKind? = nil,
        isPlanArtifactPresent: Bool = false
    ) -> SlashCommandExtractedOutput {
        var currentText = rawAssistantText
        var extractedGrillQuestion: InteractiveGrillQuestionPayload?
        var extractedLearnProposal: HarnessLearnProposal?

        // 1. Поиск и извлечение <grill_me_question> (AC-6)
        if let (grillPayloadString, textWithoutGrill) = extractXMLBlock(
            openTag: SlashCommandTokens.grillQuestionOpenTag,
            closeTag: SlashCommandTokens.grillQuestionCloseTag,
            from: currentText
        ) {
            currentText = textWithoutGrill
            if let decoded = decodeGrillQuestion(from: grillPayloadString) {
                extractedGrillQuestion = enforceRecommendedOptionIfNeeded(decoded)
            }
        }

        // 2. Поиск и извлечение <harness_learn_proposal> (AC-9)
        if let (learnPayloadString, textWithoutLearn) = extractXMLBlock(
            openTag: SlashCommandTokens.learnProposalOpenTag,
            closeTag: SlashCommandTokens.learnProposalCloseTag,
            from: currentText
        ) {
            currentText = textWithoutLearn
            extractedLearnProposal = decodeLearnProposal(from: learnPayloadString)
        }

        // 3. Очистка Markdown-текста от лишних переводов строк после удаления блоков
        let cleanedMarkdown = cleanExcessiveNewlines(currentText)

        // 4. Определение готовности плана к выполнению (Proceed — AC-7)
        let isPlanContext = (explicitSlashKind == .plan ||
                             activeStickyMode?.commandKind == .plan ||
                             isPlanArtifactPresent)
        let hasActionablePlan = isPlanContext &&
            extractedGrillQuestion == nil &&
            cleanedMarkdown.count >= Tokens.minPlanCharacterCount

        return SlashCommandExtractedOutput(
            cleanedMarkdownText: cleanedMarkdown,
            grillQuestion: extractedGrillQuestion,
            learnProposal: extractedLearnProposal,
            hasActionablePlan: hasActionablePlan
        )
    }

    // MARK: - Извлечение и декодирование XML/JSON блоков (AC-6, AC-9)

    private static func extractXMLBlock(
        openTag: String,
        closeTag: String,
        from text: String
    ) -> (payload: String, textWithoutBlock: String)? {
        guard let openRange = text.range(of: openTag),
              let closeRange = text.range(of: closeTag, range: openRange.upperBound..<text.endIndex) else {
            return nil
        }

        let payload = String(text[openRange.upperBound..<closeRange.lowerBound])
        var updatedText = text
        updatedText.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
        return (payload, updatedText)
    }

    /// Снимает внешние Markdown-ограждения блоков кода (```` ```json ... ``` ````) перед передачей в `JSONDecoder`.
    public static func stripCodeFences(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(Tokens.codeFencePrefix) else {
            return trimmed
        }

        var content = trimmed.dropFirst(Tokens.codeFencePrefix.count)
        if let newlineIndex = content.firstIndex(of: "\n") {
            content = content[content.index(after: newlineIndex)...]
        }

        if content.hasSuffix(Tokens.codeFencePrefix) {
            content = content.dropLast(Tokens.codeFencePrefix.count)
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeGrillQuestion(from rawJSON: String) -> InteractiveGrillQuestionPayload? {
        let sanitized = stripCodeFences(from: rawJSON)
        guard let data = sanitized.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(InteractiveGrillQuestionPayload.self, from: data)
    }

    private static func decodeLearnProposal(from rawJSON: String) -> HarnessLearnProposal? {
        let sanitized = stripCodeFences(from: rawJSON)
        guard let data = sanitized.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(HarnessLearnProposal.self, from: data)
    }

    /// Гарантирует наличие хотя бы одного рекомендованного варианта в карточке `/grill-me` (`AC-6`).
    private static func enforceRecommendedOptionIfNeeded(
        _ payload: InteractiveGrillQuestionPayload
    ) -> InteractiveGrillQuestionPayload {
        guard !payload.options.isEmpty else { return payload }

        let hasRecommended = payload.options.contains(where: { $0.isRecommended })
        if hasRecommended {
            return payload
        }

        var modifiedOptions = payload.options
        let first = modifiedOptions[0]
        modifiedOptions[0] = InteractiveGrillOption(
            id: first.id,
            title: first.title,
            description: first.description,
            isRecommended: true
        )

        return InteractiveGrillQuestionPayload(
            question: payload.question,
            options: modifiedOptions,
            selectedOptionID: payload.selectedOptionID
        )
    }

    /// Нормализует череду пустых строк, оставляя максимум 2 подряд.
    private static func cleanExcessiveNewlines(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        var resultLines: [String] = []
        var consecutiveBlanks = 0

        for line in lines {
            let isBlank = line.trimmingCharacters(in: .whitespaces).isEmpty
            if isBlank {
                consecutiveBlanks += 1
                if consecutiveBlanks <= Tokens.maxConsecutiveNewlines {
                    resultLines.append("")
                }
            } else {
                consecutiveBlanks = 0
                resultLines.append(line)
            }
        }

        return resultLines.joined(separator: Tokens.newlineString).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

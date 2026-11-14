// ABOUTME: EngineRuntime/Harness/SlashCommands/SlashCommandOutputExtractor.swift
// ROLE: Извлечение структурированных XML/JSON-блоков `/grill-me`, `/learn` и флага готовности плана `/plan` из ответа модели.
// BOUNDARIES: Чистая десериализация текста без UI-представлений и без файлового I/O.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (§4 Слайс 2.6b)

package import Domain
import Foundation

/// Константы извлечения структурированных артефактов из ответа модели.
package enum SlashCommandOutputExtractorTokens: Sendable {
    package static let minPlanCharacterCount = 40
    package static let codeFencePrefix = "```"
    package static let newlineCharacter: Character = "\n"
    package static let newlineString = "\n"
    package static let emptyString = ""
    package static let maxConsecutiveBlankLines = 2
}

/// Результат извлечения структурированных артефактов из ответа ассистента.
package struct SlashCommandExtractedOutput: Sendable, Equatable {
    package let cleanedMarkdownText: String
    package let grillQuestion: InteractiveGrillQuestionPayload?
    package let learnProposal: HarnessLearnProposal?
    package let hasActionablePlan: Bool

    package init(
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

/// Парсер ответов модели для извлечения `<grill_me_question>` и `<harness_learn_proposal>` с очисткой видимого Markdown.
package struct SlashCommandOutputExtractor: Sendable {
    package init() {}

    package func extract(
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

    /// Декодирует служебные XML-блоки, гарантирует наличие рекомендованной опции `/grill-me` и проверяет готовность плана.
    package static func extract(
        from rawAssistantText: String,
        activeStickyMode: SessionStickySlashMode? = nil,
        explicitSlashKind: BuiltInSlashCommandKind? = nil,
        isPlanArtifactPresent: Bool = false
    ) -> SlashCommandExtractedOutput {
        var currentText = rawAssistantText
        var extractedGrillQuestion: InteractiveGrillQuestionPayload?
        var extractedLearnProposal: HarnessLearnProposal?

        if let (grillPayloadString, textWithoutGrill) = extractXMLBlock(
            openTag: SlashCommandTokens.grillQuestionOpenTag,
            closeTag: SlashCommandTokens.grillQuestionCloseTag,
            from: currentText
        ) {
            currentText = textWithoutGrill
            if let decoded = decodeJSONPayload(InteractiveGrillQuestionPayload.self, from: grillPayloadString) {
                extractedGrillQuestion = enforceRecommendedOptionIfNeeded(decoded)
            }
        }

        if let (learnPayloadString, textWithoutLearn) = extractXMLBlock(
            openTag: SlashCommandTokens.learnProposalOpenTag,
            closeTag: SlashCommandTokens.learnProposalCloseTag,
            from: currentText
        ) {
            currentText = textWithoutLearn
            extractedLearnProposal = decodeJSONPayload(HarnessLearnProposal.self, from: learnPayloadString)
        }

        let cleanedMarkdown = cleanExcessiveNewlines(currentText)

        let isPlanContext = (explicitSlashKind == .plan ||
            activeStickyMode?.commandKind == .plan ||
            isPlanArtifactPresent)
        let hasActionablePlan = isPlanContext &&
            extractedGrillQuestion == nil &&
            cleanedMarkdown.count >= SlashCommandOutputExtractorTokens.minPlanCharacterCount

        return SlashCommandExtractedOutput(
            cleanedMarkdownText: cleanedMarkdown,
            grillQuestion: extractedGrillQuestion,
            learnProposal: extractedLearnProposal,
            hasActionablePlan: hasActionablePlan
        )
    }

    /// Снимает внешние Markdown-ограждения кодовых блоков (```` ```json ... ``` ````) перед декодированием JSON.
    package static func stripCodeFences(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(SlashCommandOutputExtractorTokens.codeFencePrefix) else {
            return trimmed
        }

        var content = trimmed.dropFirst(SlashCommandOutputExtractorTokens.codeFencePrefix.count)
        if let newlineIndex = content.firstIndex(of: SlashCommandOutputExtractorTokens.newlineCharacter) {
            content = content[content.index(after: newlineIndex)...]
        }

        if content.hasSuffix(SlashCommandOutputExtractorTokens.codeFencePrefix) {
            content = content.dropLast(SlashCommandOutputExtractorTokens.codeFencePrefix.count)
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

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

    private static func decodeJSONPayload<T: Decodable>(_ type: T.Type, from rawJSON: String) -> T? {
        let sanitized = stripCodeFences(from: rawJSON)
        guard let data = sanitized.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func enforceRecommendedOptionIfNeeded(
        _ payload: InteractiveGrillQuestionPayload
    ) -> InteractiveGrillQuestionPayload {
        guard !payload.options.isEmpty else {
            return payload
        }
        if payload.options.contains(where: \.isRecommended) {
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

    private static func cleanExcessiveNewlines(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        var resultLines: [String] = []
        var consecutiveBlanks = 0

        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                consecutiveBlanks += 1
                if consecutiveBlanks <= SlashCommandOutputExtractorTokens.maxConsecutiveBlankLines {
                    resultLines.append(SlashCommandOutputExtractorTokens.emptyString)
                }
            } else {
                consecutiveBlanks = 0
                resultLines.append(line)
            }
        }

        return resultLines
            .joined(separator: SlashCommandOutputExtractorTokens.newlineString)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

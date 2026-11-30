// ABOUTME: Domain/Entities/SlashCommandPayloads.swift
// ROLE: Структурированные конверты и полезная нагрузка интерактивных команд (/grill-me, /learn, /compact).
// BOUNDARIES: Запрещены сервисные раннеры исполнения команд и мутации дисковых файлов.
// CONTEXT: Типизированные полезные нагрузки интерактивных слэш-команд (/grill-me, /learn, /compact) в диалоге.

package import Foundation

// MARK: - Липкий режим сессии

/// Персистентное состояние активного липкого режима (Sticky Read-Only) в сессии.
package struct SessionStickySlashMode: Codable, Sendable, Equatable, Hashable {
    package let commandKind: BuiltInSlashCommandKind
    package let slug: String
    package let activatedAtTurnMessageID: UUID?
    package let blocksMutatingTools: Bool

    package init(
        commandKind: BuiltInSlashCommandKind,
        slug: String? = nil,
        activatedAtTurnMessageID: UUID? = nil,
        blocksMutatingTools: Bool = true
    ) {
        self.commandKind = commandKind
        self.slug = slug ?? commandKind.rawValue
        self.activatedAtTurnMessageID = activatedAtTurnMessageID
        self.blocksMutatingTools = blocksMutatingTools
    }
}

// MARK: - Интерактивная карточка вопроса /grill-me

/// Вариант ответа внутри интерактивной карточки вопроса `/grill-me`.
package struct InteractiveGrillOption: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let title: String
    package let description: String?
    package let isRecommended: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case isRecommended
    }

    package init(
        id: String,
        title: String,
        description: String? = nil,
        isRecommended: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description?.trimmedNonEmpty
        self.isRecommended = isRecommended
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedTitle = try container.decode(String.self, forKey: .title)
        let decodedID = try container.decodeIfPresent(String.self, forKey: .id)?.trimmedNonEmpty
            ?? "\(SlashCommandTokens.fallbackOptionIDPrefix)\(SlashCommandTokens.sanitizeSlug(decodedTitle))"
        self.id = decodedID
        self.title = decodedTitle
        self.description = try container.decodeIfPresent(String.self, forKey: .description)?.trimmedNonEmpty
        self.isRecommended = try container.decodeIfPresent(Bool.self, forKey: .isRecommended) ?? false
    }
}

/// Структурированная модель вопроса `/grill-me` для интерактивного выбора в чате.
package struct InteractiveGrillQuestionPayload: Codable, Sendable, Equatable, Hashable {
    package let question: String
    package let options: [InteractiveGrillOption]
    package var selectedOptionID: String?

    package init(
        question: String,
        options: [InteractiveGrillOption],
        selectedOptionID: String? = nil
    ) {
        self.question = question
        self.options = options
        self.selectedOptionID = selectedOptionID
    }
}

// MARK: - Черновик сохранения навыка или правила /learn

/// Тип артефакта харнеса, предлагаемого командой `/learn` к сохранению.
package enum HarnessLearnArtifactKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case skill
    case rule
}

/// Декодированный черновик `<harness_learn_proposal>` для баннера подтверждения хоста.
package struct HarnessLearnProposal: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let kind: HarnessLearnArtifactKind
    package var suggestedSlug: String
    package let title: String
    package let summary: String
    package var recommendedScope: HarnessScope
    package let markdownContent: String

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case suggestedSlug
        case title
        case summary
        case recommendedScope
        case markdownContent
    }

    package init(
        id: UUID = UUID(),
        kind: HarnessLearnArtifactKind,
        suggestedSlug: String,
        title: String,
        summary: String,
        recommendedScope: HarnessScope = .local,
        markdownContent: String
    ) {
        self.id = id
        self.kind = kind
        self.suggestedSlug = SlashCommandTokens.sanitizeSlug(suggestedSlug)
        self.title = title
        self.summary = summary
        self.recommendedScope = recommendedScope
        self.markdownContent = markdownContent
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.kind = try container.decodeIfPresent(HarnessLearnArtifactKind.self, forKey: .kind) ?? .skill
        let rawTitle = try container.decode(String.self, forKey: .title)
        let rawSlug = try container.decodeIfPresent(String.self, forKey: .suggestedSlug) ?? rawTitle
        self.suggestedSlug = SlashCommandTokens.sanitizeSlug(rawSlug)
        self.title = rawTitle
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.recommendedScope = try container.decodeIfPresent(HarnessScope.self, forKey: .recommendedScope) ?? .local
        self.markdownContent = try container.decode(String.self, forKey: .markdownContent)
    }
}

// MARK: - Метаданные чекпоинта сжатия истории /compact

/// Сериализуемый паспорт события `.contextCompacted` в сессионном журнале.
package struct ContextCompactionSummaryMetadata: Codable, Sendable, Equatable, Hashable {
    package let summaryMarkdown: String
    package let focusInstruction: String?
    package let estimatedTokensBefore: Int
    package let estimatedTokensAfter: Int
    package let compactedTurnCount: Int

    package init(
        summaryMarkdown: String,
        focusInstruction: String? = nil,
        estimatedTokensBefore: Int,
        estimatedTokensAfter: Int,
        compactedTurnCount: Int
    ) {
        self.summaryMarkdown = summaryMarkdown
        self.focusInstruction = focusInstruction?.trimmedNonEmpty
        self.estimatedTokensBefore = max(0, estimatedTokensBefore)
        self.estimatedTokensAfter = max(0, estimatedTokensAfter)
        self.compactedTurnCount = max(0, compactedTurnCount)
    }
}

// ABOUTME: Domain/Entities/ConversationMessage.swift
// ROLE: Доменная сущность сообщения группового диалога, итогов интерактивов и состояния подтверждения отката.
// BOUNDARIES: Запрещены парсинг разметки Markdown (вынесен в ValueObjects) и UI-компоненты пузырей сообщений.
// CONTEXT: Базовая модель сообщений таймлайна чата в модуле Domain пакета AgenticFactoryKit.

package import Foundation

/// Роль автора сообщения в потоке диалога рабочей области.
package enum ConversationMessageRole: String, Sendable, Equatable, Codable, CaseIterable {
    case user
    case agent
    case systemStatus
}

/// Пользовательская оценка качества выполнения задачи агентом для телеметрии хода.
package enum AgentTurnTaskRating: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case positive
    case negative
}

/// Состояние подтверждения отката диалога и изменений файлов к точке чекпоинта.
package struct ConversationUndoConfirmationState: Sendable, Equatable {
    package let messageID: UUID
    package let promptText: String
    package let attachments: [AgentArtifactItem]
    package let mentions: [AtMentionAttachment]
    package let hasFileChangesFromTurnOnward: Bool
    package var revertFileChanges: Bool

    package init(
        messageID: UUID,
        promptText: String,
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        hasFileChangesFromTurnOnward: Bool,
        // swiftlint:disable:next discouraged_optional_boolean
        revertFileChanges: Bool? = nil
    ) {
        self.messageID = messageID
        self.promptText = promptText
        self.attachments = attachments
        self.mentions = mentions
        self.hasFileChangesFromTurnOnward = hasFileChangesFromTurnOnward
        self.revertFileChanges = revertFileChanges ?? false
    }
}

/// Зафиксированная пара «вопрос — выбранный ответ» для компактного итога `/grill-me` в ленте.
package struct ConversationGrillAnswerRow: Sendable, Equatable, Hashable, Codable {
    package let question: String
    package let selectedAnswer: String

    package init(question: String, selectedAnswer: String) {
        self.question = question
        self.selectedAnswer = selectedAnswer
    }
}

/// Компактный зафиксированный итог завершённого интерактивного сценария в ленте чата.
package enum ConversationInteractiveOutcome: Sendable, Equatable, Hashable, Codable {
    case grillSummary(rows: [ConversationGrillAnswerRow])
    case learnDecision(kind: HarnessLearnArtifactKind, slug: String, accepted: Bool)
    case planConfirmed
}

/// Хронологический сегмент вывода агента внутри одного хода (текстовый фрагмент или блок операций).
package enum ConversationTimelineSegment: Identifiable, Sendable, Equatable, Hashable, Codable {
    case text(id: UUID, content: String, blobReference: SessionBlobReference? = nil)
    case steps(id: UUID, items: [ConversationAgentStepItem])

    package var id: UUID {
        switch self {
        case let .text(id, _, _), let .steps(id, _):
            id
        }
    }

    package var isText: Bool {
        if case .text = self {
            return true
        }
        return false
    }

    package var isSteps: Bool {
        if case .steps = self {
            return true
        }
        return false
    }
}

package extension [ConversationTimelineSegment] {
    /// Собирает плоский список шагов из всех `.steps`-сегментов в хронологическом порядке.
    var flattenedSteps: [ConversationAgentStepItem] {
        flatMap { segment -> [ConversationAgentStepItem] in
            if case let .steps(_, items) = segment {
                return items
            }
            return []
        }
    }
}

/// Неизменяемая доменная сущность сообщения в потоке вывода диалога агента.
package struct ConversationMessage: Identifiable, Sendable, Equatable, Codable {
    package static let longPromptMaxCharacters: Int = 220
    package static let longPromptMaxNewlines: Int = 4
    package static let firstLinePreviewMaxCharacters: Int = 80

    package var id: UUID
    package let role: ConversationMessageRole
    package var text: String
    package var isStreaming: Bool
    package var timestamp: Date
    package var attachments: [AgentArtifactItem]
    package var mentions: [AtMentionAttachment]
    package var externalHookSteps: [ConversationAgentStepItem]
    package var executionSteps: [ConversationAgentStepItem]
    package var timelineSegments: [ConversationTimelineSegment]
    package var totalWorkedDurationMilliseconds: Int?
    package var hasFileChangesInTurn: Bool
    package var invokedSlashCommandSlug: String?
    package var grillQuestionPayload: InteractiveGrillQuestionPayload?
    package var hasActionablePlanArtifact: Bool
    package var compactionSummary: ContextCompactionSummaryMetadata?
    package var actorTag: AgentActorTag
    package var actorRoleTitle: String?
    package var interactiveOutcome: ConversationInteractiveOutcome?
    package var taskRating: AgentTurnTaskRating?
    package var deliveryStatus: PromptTurnDeliveryStatus?
    package var turnError: ConversationTurnErrorInfo?
    package var reasoningSummary: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case role
        case text
        case isStreaming
        case timestamp
        case attachments
        case mentions
        case externalHookSteps
        case executionSteps
        case timelineSegments
        case totalWorkedDurationMilliseconds
        case hasFileChangesInTurn
        case invokedSlashCommandSlug
        case grillQuestionPayload
        case hasActionablePlanArtifact
        case compactionSummary
        case actorTag
        case actorRoleTitle
        case interactiveOutcome
        case taskRating
        case deliveryStatus
        case turnError
        case reasoningSummary
    }

    package init(
        id: UUID = UUID(),
        role: ConversationMessageRole,
        text: String,
        isStreaming: Bool = false,
        timestamp: Date = Date(),
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        externalHookSteps: [ConversationAgentStepItem] = [],
        executionSteps: [ConversationAgentStepItem] = [],
        timelineSegments: [ConversationTimelineSegment] = [],
        totalWorkedDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        invokedSlashCommandSlug: String? = nil,
        grillQuestionPayload: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlanArtifact: Bool = false,
        compactionSummary: ContextCompactionSummaryMetadata? = nil,
        actorTag: AgentActorTag = .mainAgent,
        actorRoleTitle: String? = nil,
        interactiveOutcome: ConversationInteractiveOutcome? = nil,
        taskRating: AgentTurnTaskRating? = nil,
        deliveryStatus: PromptTurnDeliveryStatus? = nil,
        turnError: ConversationTurnErrorInfo? = nil,
        reasoningSummary: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.isStreaming = isStreaming
        self.timestamp = timestamp
        self.attachments = attachments
        self.mentions = mentions
        self.externalHookSteps = externalHookSteps
        self.executionSteps = executionSteps
        self.timelineSegments = timelineSegments
        self.totalWorkedDurationMilliseconds = totalWorkedDurationMilliseconds
        self.hasFileChangesInTurn = hasFileChangesInTurn
        self.invokedSlashCommandSlug = invokedSlashCommandSlug
        self.grillQuestionPayload = grillQuestionPayload
        self.hasActionablePlanArtifact = hasActionablePlanArtifact
        self.compactionSummary = compactionSummary
        self.actorTag = actorTag
        self.actorRoleTitle = actorRoleTitle
        self.interactiveOutcome = interactiveOutcome
        self.taskRating = taskRating
        self.deliveryStatus = deliveryStatus
        self.turnError = turnError
        self.reasoningSummary = reasoningSummary
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.role = try container.decode(ConversationMessageRole.self, forKey: .role)
        self.text = try container.decode(String.self, forKey: .text)
        self.isStreaming = try container.decodeIfPresent(Bool.self, forKey: .isStreaming) ?? false
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.attachments = try container.decodeIfPresent([AgentArtifactItem].self, forKey: .attachments) ?? []
        self.mentions = try container.decodeIfPresent([AtMentionAttachment].self, forKey: .mentions) ?? []
        self.externalHookSteps = try container.decodeIfPresent(
            [ConversationAgentStepItem].self,
            forKey: .externalHookSteps
        ) ?? []
        self.executionSteps = try container
            .decodeIfPresent([ConversationAgentStepItem].self, forKey: .executionSteps) ?? []
        self.timelineSegments = try container
            .decodeIfPresent([ConversationTimelineSegment].self, forKey: .timelineSegments) ?? []
        self.totalWorkedDurationMilliseconds = try container.decodeIfPresent(
            Int.self,
            forKey: .totalWorkedDurationMilliseconds
        )
        self.hasFileChangesInTurn = try container.decodeIfPresent(Bool.self, forKey: .hasFileChangesInTurn) ?? false
        self.invokedSlashCommandSlug = try container.decodeIfPresent(String.self, forKey: .invokedSlashCommandSlug)
        self.grillQuestionPayload = try container.decodeIfPresent(
            InteractiveGrillQuestionPayload.self,
            forKey: .grillQuestionPayload
        )
        self.hasActionablePlanArtifact = try container
            .decodeIfPresent(Bool.self, forKey: .hasActionablePlanArtifact) ?? false
        self.compactionSummary = try container.decodeIfPresent(
            ContextCompactionSummaryMetadata.self,
            forKey: .compactionSummary
        )
        self.actorTag = try container.decodeIfPresent(AgentActorTag.self, forKey: .actorTag) ?? .mainAgent
        self.actorRoleTitle = try container.decodeIfPresent(String.self, forKey: .actorRoleTitle)
        self.interactiveOutcome = try container.decodeIfPresent(
            ConversationInteractiveOutcome.self,
            forKey: .interactiveOutcome
        )
        self.taskRating = try container.decodeIfPresent(AgentTurnTaskRating.self, forKey: .taskRating)
        self.deliveryStatus = try container.decodeIfPresent(PromptTurnDeliveryStatus.self, forKey: .deliveryStatus)
        self.turnError = try container.decodeIfPresent(ConversationTurnErrorInfo.self, forKey: .turnError)
        self.reasoningSummary = try container.decodeIfPresent(String.self, forKey: .reasoningSummary)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(role, forKey: .role)
        try container.encode(text, forKey: .text)
        if isStreaming {
            try container.encode(isStreaming, forKey: .isStreaming)
        }
        try container.encode(timestamp, forKey: .timestamp)
        if !attachments.isEmpty {
            try container.encode(attachments, forKey: .attachments)
        }
        if !mentions.isEmpty {
            try container.encode(mentions, forKey: .mentions)
        }
        if !externalHookSteps.isEmpty {
            try container.encode(externalHookSteps, forKey: .externalHookSteps)
        }
        if !executionSteps.isEmpty {
            try container.encode(executionSteps, forKey: .executionSteps)
        }
        if !timelineSegments.isEmpty {
            try container.encode(timelineSegments, forKey: .timelineSegments)
        }
        try container.encodeIfPresent(totalWorkedDurationMilliseconds, forKey: .totalWorkedDurationMilliseconds)
        if hasFileChangesInTurn {
            try container.encode(hasFileChangesInTurn, forKey: .hasFileChangesInTurn)
        }
        try container.encodeIfPresent(invokedSlashCommandSlug, forKey: .invokedSlashCommandSlug)
        try container.encodeIfPresent(grillQuestionPayload, forKey: .grillQuestionPayload)
        if hasActionablePlanArtifact {
            try container.encode(hasActionablePlanArtifact, forKey: .hasActionablePlanArtifact)
        }
        try container.encodeIfPresent(compactionSummary, forKey: .compactionSummary)
        if actorTag != .mainAgent {
            try container.encode(actorTag, forKey: .actorTag)
        }
        try container.encodeIfPresent(actorRoleTitle, forKey: .actorRoleTitle)
        try container.encodeIfPresent(interactiveOutcome, forKey: .interactiveOutcome)
        try container.encodeIfPresent(taskRating, forKey: .taskRating)
        try container.encodeIfPresent(deliveryStatus, forKey: .deliveryStatus)
        try container.encodeIfPresent(turnError, forKey: .turnError)
        try container.encodeIfPresent(reasoningSummary, forKey: .reasoningSummary)
    }

    /// Определяет, превышает ли промпт лимит для начального показа в сжатом виде.
    package var isLongUserPrompt: Bool {
        guard role == .user else { return false }
        if text.count > Self.longPromptMaxCharacters {
            return true
        }
        let newlineCount = text.reduce(into: 0) { count, char in
            if char == "\n" {
                count += 1
            }
        }
        return newlineCount >= Self.longPromptMaxNewlines
    }

    /// Первая непустая строка текста для превью в якорной навигации.
    package var firstLinePreview: String {
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                return String(trimmed.prefix(Self.firstLinePreviewMaxCharacters))
            }
        }
        return ""
    }

    /// Суммарная длительность хода агента в миллисекундах.
    package var resolvedWorkedDurationMilliseconds: Int {
        totalWorkedDurationMilliseconds ?? executionSteps.compactMap(\.durationMilliseconds).reduce(0, +)
    }
}

package extension Set {
    /// Переключает наличие элемента в множестве: удаляет при наличии либо вставляет при отсутствии.
    mutating func toggle(_ member: Element) {
        if contains(member) {
            remove(member)
        } else {
            insert(member)
        }
    }
}

package extension String {
    /// Текст без крайних пробелов и переносов строк либо `nil`, если строка пуста.
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

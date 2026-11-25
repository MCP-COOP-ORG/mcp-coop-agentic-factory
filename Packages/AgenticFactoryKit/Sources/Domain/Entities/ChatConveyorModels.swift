// ABOUTME: Domain/Entities/ChatConveyorModels.swift
// ROLE: Доменные модели конвейерной ленты чата: статусы доставки промптов, ошибки хода, элементы очереди и фаза Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и логика UI-рендеринга; все типы строго Sendable и Equatable.
// CONTEXT: Модуль Domain пакета AgenticFactoryKit для конвейерного мессенджера и FIFO-очереди промптов.

package import Foundation

/// Жизненный статус выполнения пользовательского промпта в конвейере ленты чата.
package enum PromptTurnDeliveryStatus: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case queued
    case inProgress
    case completed
    case failed
    case cancelled
}

/// Структурированное описание системной ошибки или остановки хода для отображения по центру ленты и персистенции.
package struct ConversationTurnErrorInfo: Sendable, Equatable, Hashable, Codable {
    package let title: String
    package let detail: String?
    package let isCancellation: Bool
    package let sourceUserMessageID: UUID?
    package let actorTag: AgentActorTag

    private enum CodingKeys: String, CodingKey {
        case title
        case detail
        case isCancellation
        case sourceUserMessageID
        case actorTag
    }

    package init(
        title: String,
        detail: String? = nil,
        isCancellation: Bool = false,
        sourceUserMessageID: UUID? = nil,
        actorTag: AgentActorTag = .mainAgent
    ) {
        self.title = title
        self.detail = detail
        self.isCancellation = isCancellation
        self.sourceUserMessageID = sourceUserMessageID
        self.actorTag = actorTag
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decode(String.self, forKey: .title)
        self.detail = try container.decodeIfPresent(String.self, forKey: .detail)
        self.isCancellation = try container.decodeIfPresent(Bool.self, forKey: .isCancellation) ?? false
        self.sourceUserMessageID = try container.decodeIfPresent(UUID.self, forKey: .sourceUserMessageID)
        self.actorTag = try container.decodeIfPresent(AgentActorTag.self, forKey: .actorTag) ?? .mainAgent
    }
}

/// Элемент локальной FIFO-очереди промптов, ожидающий запуска в активной сессии.
package struct QueuedPromptItem: Identifiable, Sendable, Equatable {
    package let id: UUID
    package let enqueuedAt: Date
    package let prompt: String
    package let actorTag: AgentActorTag
    package let resolvedMentions: [AtMentionAttachment]
    package let attachmentURLs: [URL]
    package let invokedSlashCommand: ParsedSlashCommandInvocation?

    package init(
        id: UUID = UUID(),
        enqueuedAt: Date = Date(),
        prompt: String,
        actorTag: AgentActorTag = .mainAgent,
        resolvedMentions: [AtMentionAttachment] = [],
        attachmentURLs: [URL] = [],
        invokedSlashCommand: ParsedSlashCommandInvocation? = nil
    ) {
        self.id = id
        self.enqueuedAt = enqueuedAt
        self.prompt = prompt
        self.actorTag = actorTag
        self.resolvedMentions = resolvedMentions
        self.attachmentURLs = attachmentURLs
        self.invokedSlashCommand = invokedSlashCommand
    }
}

/// Живое состояние ожидания ответа LLM / фазы рассуждений конкретного актора (`[MA]`, `[SA-1..N]`).
package struct ChatActorThinkingState: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let actorTag: AgentActorTag
    package var moduleSlot: AgentModelModuleKind
    package let startedAt: Date
    package var reasoningText: String
    package var statusDetail: String?
    package var isWarning: Bool

    private enum CodingKeys: String, CodingKey {
        case actorTag
        case moduleSlot
        case startedAt
        case reasoningText
        case statusDetail
        case isWarning
    }

    package var id: String {
        actorTag.code
    }

    package init(
        actorTag: AgentActorTag,
        moduleSlot: AgentModelModuleKind = .thinking,
        startedAt: Date = Date(),
        reasoningText: String = "",
        statusDetail: String? = nil,
        isWarning: Bool = false
    ) {
        self.actorTag = actorTag
        self.moduleSlot = moduleSlot
        self.startedAt = startedAt
        self.reasoningText = reasoningText
        self.statusDetail = statusDetail
        self.isWarning = isWarning
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.actorTag = try container.decode(AgentActorTag.self, forKey: .actorTag)
        self.moduleSlot = try container.decodeIfPresent(AgentModelModuleKind.self, forKey: .moduleSlot) ?? .thinking
        self.startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        self.reasoningText = try container.decodeIfPresent(String.self, forKey: .reasoningText) ?? ""
        self.statusDetail = try container.decodeIfPresent(String.self, forKey: .statusDetail)
        self.isWarning = try container.decodeIfPresent(Bool.self, forKey: .isWarning) ?? false
    }
}

/// Буфер потокового вывода финального ответа конкретного актора (`[MA]`, `[SA-1..N]`) до фиксации в ленте.
package struct ChatActorStreamingState: Identifiable, Sendable, Equatable, Hashable {
    package let bubbleID: UUID
    package let actorTag: AgentActorTag
    package var actorRoleTitle: String?
    package var text: String
    package let startedAt: Date

    package var id: String {
        actorTag.code
    }

    package init(
        bubbleID: UUID = UUID(),
        actorTag: AgentActorTag,
        actorRoleTitle: String? = nil,
        text: String = "",
        startedAt: Date = Date()
    ) {
        self.bubbleID = bubbleID
        self.actorTag = actorTag
        self.actorRoleTitle = actorRoleTitle
        self.text = text
        self.startedAt = startedAt
    }
}

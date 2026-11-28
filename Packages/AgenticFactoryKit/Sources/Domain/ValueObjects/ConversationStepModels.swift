// ABOUTME: Domain/ValueObjects/ConversationStepModels.swift
// ROLE: Модели шагов выполнения операций агента (телеметрия, тайминги, дифф) и блоков Markdown.
// BOUNDARIES: Запрещены агрегаты полного сообщения (ConversationMessage) и стейт диалога.
// CONTEXT: Value-объекты шагов и разметки ленты чата в модуле Domain пакета AgenticFactoryKit.

package import Foundation

/// Тип процесса или шага выполнения внутри хода агента.
package enum ConversationProcessKind: Sendable, Equatable, Hashable, Codable {
    /// Внутреннее размышление модели ([THK] / <thought>).
    case thinking
    /// Исполнение кодинг-инструмента.
    case tool(AgentToolKind)
    /// Исполнение внешнего хука сессии/промпта.
    case externalHook(AgentHookEventKind)
    /// Делегирование задачи вспомогательному саб-агенту.
    case subagentSpawn
    /// Переход управления в специализированный когнитивный узел графа ([DEC] или [EXC]).
    case cognitiveNode(AgentModelModuleKind)
    /// Пользовательский или MCP-инструмент / процесс.
    case custom(String)
}

/// Статус завершения шага процесса в интерактивной шкале.
package enum ConversationStepExecutionStatus: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case running
    case succeeded
    case warning
    case failed
}

/// Модель одного атомарного шага работы агента внутри раскрывающейся группы.
package struct ConversationAgentStepItem: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package var kind: ConversationProcessKind
    package var title: String
    package var targetLabel: String?
    package var filePath: String?
    package var diffStat: AgentDiffLineStat?
    package var durationMilliseconds: Int?
    package var status: ConversationStepExecutionStatus
    package var detailContent: String?
    package var blobReference: SessionBlobReference?
    package var actorTag: AgentActorTag
    package var startedAt: Date?
    package var completedAt: Date?

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case title
        case targetLabel
        case filePath
        case diffStat
        case durationMilliseconds
        case status
        case detailContent
        case blobReference
        case actorTag
        case startedAt
        case completedAt
    }

    package init(
        id: UUID = UUID(),
        kind: ConversationProcessKind,
        title: String,
        targetLabel: String? = nil,
        filePath: String? = nil,
        diffStat: AgentDiffLineStat? = nil,
        durationMilliseconds: Int? = nil,
        status: ConversationStepExecutionStatus = .running,
        detailContent: String? = nil,
        blobReference: SessionBlobReference? = nil,
        actorTag: AgentActorTag = .mainAgent,
        startedAt: Date? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.targetLabel = targetLabel
        self.filePath = filePath
        self.diffStat = diffStat
        self.durationMilliseconds = durationMilliseconds
        self.status = status
        self.detailContent = detailContent
        self.blobReference = blobReference
        self.actorTag = actorTag
        self.startedAt = startedAt
        self.completedAt = completedAt
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.kind = try container.decode(ConversationProcessKind.self, forKey: .kind)
        self.title = try container.decode(String.self, forKey: .title)
        self.targetLabel = try container.decodeIfPresent(String.self, forKey: .targetLabel)
        self.filePath = try container.decodeIfPresent(String.self, forKey: .filePath)
        self.diffStat = try container.decodeIfPresent(AgentDiffLineStat.self, forKey: .diffStat)
        self.durationMilliseconds = try container.decodeIfPresent(Int.self, forKey: .durationMilliseconds)
        self.status = try container.decodeIfPresent(ConversationStepExecutionStatus.self, forKey: .status) ?? .running
        self.detailContent = try container.decodeIfPresent(String.self, forKey: .detailContent)
        self.blobReference = try container.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference)
        self.actorTag = try container.decodeIfPresent(AgentActorTag.self, forKey: .actorTag) ?? .mainAgent
        self.startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        self.completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(targetLabel, forKey: .targetLabel)
        try container.encodeIfPresent(filePath, forKey: .filePath)
        try container.encodeIfPresent(diffStat, forKey: .diffStat)
        try container.encodeIfPresent(durationMilliseconds, forKey: .durationMilliseconds)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(detailContent, forKey: .detailContent)
        try container.encodeIfPresent(blobReference, forKey: .blobReference)
        if actorTag != .mainAgent {
            try container.encode(actorTag, forKey: .actorTag)
        }
        try container.encodeIfPresent(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(completedAt, forKey: .completedAt)
    }
}

/// Структурированный блок форматирования ответа агента: заголовки, абзацы, списки, цитаты, разделители и блоки кода.
package enum ConversationMarkdownBlock: Identifiable, Sendable, Equatable, Hashable {
    case heading(id: Int, level: Int, text: String)
    case textParagraph(id: Int, text: String)
    case bulletList(id: Int, items: [String])
    case orderedList(id: Int, start: Int, items: [String])
    case blockquote(id: Int, text: String)
    case thematicBreak(id: Int)
    case codeBlock(id: Int, language: String?, code: String)

    package var id: Int {
        switch self {
        case let .heading(id, _, _),
             let .textParagraph(id, _),
             let .bulletList(id, _),
             let .orderedList(id, _, _),
             let .blockquote(id, _),
             let .thematicBreak(id),
             let .codeBlock(id, _, _):
            id
        }
    }
}

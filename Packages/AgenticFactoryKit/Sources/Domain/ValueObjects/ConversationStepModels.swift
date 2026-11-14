// ABOUTME: Domain/ValueObjects/ConversationStepModels.swift
// ROLE: Значимые модели шагов выполнения агента (ConversationAgentStepItem) и блоков Markdown.
// BOUNDARIES: Запрещены агрегаты полного сообщения (ConversationMessage) и стейт диалога.
// CONTEXT: .context/entities/modules/mod-domain.md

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
        blobReference: SessionBlobReference? = nil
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
    }
}

/// Структурированный блок форматирования ответа агента: обычный текст или блок кода с подсветкой.
package enum ConversationMarkdownBlock: Identifiable, Sendable, Equatable, Hashable {
    case textParagraph(id: Int, text: String)
    case codeBlock(id: Int, language: String?, code: String)

    package var id: Int {
        switch self {
        case let .textParagraph(id, _):
            return id
        case let .codeBlock(id, _, _):
            return id
        }
    }
}

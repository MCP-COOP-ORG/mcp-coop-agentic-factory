// ABOUTME: Domain/ValueObjects/ConversationStepModels.swift
// ROLE: Доменные модели шагов хода (ConversationStepItem, ConversationStepKind, ConversationStepStatus).
// BOUNDARIES: Запрещены зависимости от SwiftUI, ThemePalette и сторов PresentationState.
// CONTEXT: Моделирует атомарные шаги выполнения инструментов, размышлений и статусы ходов диалога.

package import Foundation

/// Тип процесса или шага выполнения внутри хода агента.
package enum ConversationProcessKind: Sendable, Equatable, Hashable, Codable {
    /// Внутреннее размышление модели (`Think` / `<thought>`).
    case thinking
    /// Исполнение кодинг-инструмента.
    case tool(AgentToolKind)
    /// Исполнение внешнего хука сессии/промпта.
    case externalHook(AgentHookEventKind)
    /// Делегирование задачи дочернему агенту.
    case subagentSpawn
    /// Переход управления в специализированный когнитивный узел графа (`Decide` или `Execute`).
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
    package var actorTag: AgentInstanceID
    package var startedAt: Date?
    package var completedAt: Date?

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
        actorTag: AgentInstanceID = .defaultRoot,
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
}

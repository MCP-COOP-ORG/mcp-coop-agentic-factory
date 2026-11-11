//
//  ConversationMessageModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели сообщений потока диалога между пользователем и агентом, шагов исполнения, блоков разметки и отката чекпоинтов (SDD AC-1..AC-10 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

/// Роль автора сообщения в потоке диалога рабочей области.
public enum ConversationMessageRole: String, Sendable, Equatable, Codable, CaseIterable {
    /// Сообщение (промпт), отправленное пользователем из `PromptComposer`.
    case user
    /// Ответ или потоковый вывод агента в `AgentOutput`.
    case agent
}

/// Тип процесса или шага выполнения внутри хода агента (AC-4, AC-5).
nonisolated public enum ConversationProcessKind: Sendable, Equatable, Hashable, Codable {
    /// Внутреннее размышление модели (`[THK]` / `<thought>`).
    case thinking
    /// Исполнение кодинг-инструмента (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`).
    case tool(AgentToolKind)
    /// Исполнение внешнего хука сессии/промпта (`SessionStart`, `UserPromptSubmit`).
    case externalHook(AgentHookEventKind)
    /// Делегирование задачи вспомогательному саб-агенту (`[SA-1..3]`).
    case subagentSpawn
    /// Переход управления в специализированный когнитивный узел графа (`[DEC]` или `[EXC]` — `AC-8`).
    case cognitiveNode(AgentModelModuleKind)
    /// Пользовательский или MCP-инструмент / процесс.
    case custom(String)
}

/// Статус завершения шага процесса в интерактивной шкале (AC-4, AC-6).
nonisolated public enum ConversationStepExecutionStatus: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case running
    case succeeded
    case warning
    case failed
}

/// Модель одного атомарного шага работы агента внутри раскрывающейся группы `Worked for Xs` (AC-4, AC-6).
nonisolated public struct ConversationAgentStepItem: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public var kind: ConversationProcessKind
    public var title: String
    public var targetLabel: String?
    public var filePath: String?
    public var diffStat: AgentDiffLineStat?
    public var durationMilliseconds: Int?
    public var status: ConversationStepExecutionStatus
    public var detailContent: String?
    public var blobReference: SessionBlobReference?

    public init(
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

    /// Единая фабрика шага когнитивного узла графа (`.cognitiveNode(module)`) без повторения `kind` и `title: module.bracketedBadge` (`100% DRY`).
    public static func cognitiveNodeStep(
        id: UUID,
        module: AgentModelModuleKind,
        targetLabel: String,
        durationMilliseconds: Int? = nil,
        status: ConversationStepExecutionStatus,
        detailContent: String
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

    /// Показывает, содержит ли данный шаг модификацию файлов (`diffStat != nil` или вызов `write_file` / `edit_file` — `100% DRY`).
    public var hasFileChanges: Bool {
        if diffStat != nil {
            return true
        }
        if case let .tool(toolKind) = kind {
            return toolKind.isFileMutation
        }
        return false
    }

    /// Показывает, относится ли шаг к браузерному контуру `[SA-4] Browser` (`browser_*` инструменты или делегирование в `browser` / `SA-4` — `con-runtime-hardened-browser AC-8`).
    public var representsBrowserActivity: Bool {
        switch kind {
        case let .tool(toolKind):
            if toolKind.isBrowserTool {
                return true
            }
            if toolKind == .delegateSubagent, let targetLabel {
                return targetLabel.localizedCaseInsensitiveContains("browser")
                    || targetLabel.localizedCaseInsensitiveContains("sa-4")
            }
            return false
        case .subagentSpawn:
            guard let targetLabel else { return false }
            return targetLabel.localizedCaseInsensitiveContains("browser")
                || targetLabel.localizedCaseInsensitiveContains("sa-4")
        case .thinking, .externalHook, .cognitiveNode, .custom:
            return false
        }
    }
}

/// Состояние модального окна подтверждения отката диалога к чекпоинту (AC-3).
nonisolated public struct ConversationUndoConfirmationState: Sendable, Equatable {
    public let messageID: UUID
    public let promptText: String
    public let attachments: [AgentArtifactItem]
    public let mentions: [AtMentionAttachment]
    public let hasFileChangesFromTurnOnward: Bool
    public var revertFileChanges: Bool

    public init(
        messageID: UUID,
        promptText: String,
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        hasFileChangesFromTurnOnward: Bool,
        revertFileChanges: Bool? = nil
    ) {
        self.messageID = messageID
        self.promptText = promptText
        self.attachments = attachments
        self.mentions = mentions
        self.hasFileChangesFromTurnOnward = hasFileChangesFromTurnOnward
        self.revertFileChanges = revertFileChanges ?? hasFileChangesFromTurnOnward
    }
}

/// Структурированный блок форматирования ответа агента: обычный текст или блок кода с подсветкой и языком (AC-7).
nonisolated public enum ConversationMarkdownBlock: Identifiable, Sendable, Equatable, Hashable {
    case textParagraph(id: Int, text: String)
    case codeBlock(id: Int, language: String?, code: String)

    public var id: Int {
        switch self {
        case let .textParagraph(id, _):
            return id
        case let .codeBlock(id, _, _):
            return id
        }
    }
}

/// Неизменяемая доменная сущность одного сообщения в потоке вывода диалога (`Features.AgentOutput`).
nonisolated public struct ConversationMessage: Identifiable, Sendable, Equatable, Codable {
    public static let longPromptMaxCharacters: Int = 220
    public static let longPromptMaxNewlines: Int = 4
    public static let firstLinePreviewMaxCharacters: Int = 80

    public var id: UUID
    public let role: ConversationMessageRole
    public var text: String
    public var isStreaming: Bool
    public var timestamp: Date
    public var attachments: [AgentArtifactItem]
    public var mentions: [AtMentionAttachment]
    public var externalHookSteps: [ConversationAgentStepItem]
    public var executionSteps: [ConversationAgentStepItem]
    public var totalWorkedDurationMilliseconds: Int?
    public var hasFileChangesInTurn: Bool
    public var invokedSlashCommandSlug: String?
    public var grillQuestionPayload: InteractiveGrillQuestionPayload?
    public var hasActionablePlanArtifact: Bool
    public var compactionSummary: ContextCompactionSummaryMetadata?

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
        case totalWorkedDurationMilliseconds
        case hasFileChangesInTurn
        case invokedSlashCommandSlug
        case grillQuestionPayload
        case hasActionablePlanArtifact
        case compactionSummary
    }

    public init(
        id: UUID = UUID(),
        role: ConversationMessageRole,
        text: String,
        isStreaming: Bool = false,
        timestamp: Date = Date(),
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        externalHookSteps: [ConversationAgentStepItem] = [],
        executionSteps: [ConversationAgentStepItem] = [],
        totalWorkedDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        invokedSlashCommandSlug: String? = nil,
        grillQuestionPayload: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlanArtifact: Bool = false,
        compactionSummary: ContextCompactionSummaryMetadata? = nil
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
        self.totalWorkedDurationMilliseconds = totalWorkedDurationMilliseconds
        self.hasFileChangesInTurn = hasFileChangesInTurn
        self.invokedSlashCommandSlug = invokedSlashCommandSlug
        self.grillQuestionPayload = grillQuestionPayload
        self.hasActionablePlanArtifact = hasActionablePlanArtifact
        self.compactionSummary = compactionSummary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.role = try container.decode(ConversationMessageRole.self, forKey: .role)
        self.text = try container.decode(String.self, forKey: .text)
        self.isStreaming = try container.decodeIfPresent(Bool.self, forKey: .isStreaming) ?? false
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.attachments = try container.decodeIfPresent([AgentArtifactItem].self, forKey: .attachments) ?? []
        self.mentions = try container.decodeIfPresent([AtMentionAttachment].self, forKey: .mentions) ?? []
        self.externalHookSteps = try container.decodeIfPresent([ConversationAgentStepItem].self, forKey: .externalHookSteps) ?? []
        self.executionSteps = try container.decodeIfPresent([ConversationAgentStepItem].self, forKey: .executionSteps) ?? []
        self.totalWorkedDurationMilliseconds = try container.decodeIfPresent(Int.self, forKey: .totalWorkedDurationMilliseconds)
        self.hasFileChangesInTurn = try container.decodeIfPresent(Bool.self, forKey: .hasFileChangesInTurn) ?? false
        self.invokedSlashCommandSlug = try container.decodeIfPresent(String.self, forKey: .invokedSlashCommandSlug)
        self.grillQuestionPayload = try container.decodeIfPresent(InteractiveGrillQuestionPayload.self, forKey: .grillQuestionPayload)
        self.hasActionablePlanArtifact = try container.decodeIfPresent(Bool.self, forKey: .hasActionablePlanArtifact) ?? false
        self.compactionSummary = try container.decodeIfPresent(ContextCompactionSummaryMetadata.self, forKey: .compactionSummary)
    }

    /// Определяет, является ли промпт пользователя длинным (> 220 символов или >= 4 строк) для сворачивания в 4 строки (AC-1).
    public var isLongUserPrompt: Bool {
        guard role == .user else { return false }
        if text.count > Self.longPromptMaxCharacters {
            return true
        }
        let newlineCount = text.reduce(into: 0) { count, char in
            if char == "\n" { count += 1 }
        }
        return newlineCount >= Self.longPromptMaxNewlines
    }

    /// Первая непустая строка текста (до 80 символов) для всплывающей подсказки в левом dot-рейле якорей (AC-9).
    public var firstLinePreview: String {
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                return String(trimmed.prefix(Self.firstLinePreviewMaxCharacters))
            }
        }
        return ""
    }

    /// Итоговая длительность выполнения шагов хода агента в миллисекундах (`totalWorkedDurationMilliseconds` или сумма длительностей `executionSteps` — `100% DRY`).
    public var resolvedWorkedDurationMilliseconds: Int {
        totalWorkedDurationMilliseconds ?? executionSteps.compactMap(\.durationMilliseconds).reduce(0, +)
    }
}

public extension Set {
    /// Переключает наличие элемента в множестве: удаляет, если он уже есть, или добавляет, если отсутствует (`100% DRY`).
    nonisolated mutating func toggle(_ member: Element) {
        if contains(member) {
            remove(member)
        } else {
            insert(member)
        }
    }
}

public extension String {
    /// Возвращает текст без крайних пробелов и переносов строк (`DRY` для `Domain`, `Core` и `Features`).
    nonisolated var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

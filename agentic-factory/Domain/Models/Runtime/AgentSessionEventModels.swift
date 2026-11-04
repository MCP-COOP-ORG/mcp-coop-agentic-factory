//
//  AgentSessionEventModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели персистентности сессий (Event Sourcing JSONL), выноса крупных блобов (BlobReference), инкапсуляции контекста саб-агентов (SubagentContextSlice) и шины событий (AC-7, AC-8, AC-10 / Clean Architecture / Sendable / Codable)
//

import Foundation

// MARK: - Сериализуемая запись лога рантайма (Nonisolated Codable Bridge к AgentLogEntry)

/// Независимая от `@MainActor` сериализуемая запись лога рантайма (`Codable & Sendable`),
/// используемая внутри `AgentSessionEvent` и `JSONLSessionEventStore` для фоновой записи без переключения потоков.
/// На `@MainActor` конвертируется в `AgentLogEntry` для отображения во вкладке `Inspector -> Logs`.
nonisolated public struct AgentRuntimeLogRecord: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public let level: AgentLogLevel
    public let actorTag: AgentActorTag
    public let message: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.level = level
        self.actorTag = actorTag
        self.message = message
        self.timestamp = timestamp
    }
}

public extension AgentLogEntry {
    /// Конвертирует фоновую запись лога рантайма в UI-модель инспектора (`100% DRY`).
    init(runtimeRecord: AgentRuntimeLogRecord) {
        self.init(
            id: runtimeRecord.id,
            level: runtimeRecord.level,
            actorTag: runtimeRecord.actorTag,
            message: runtimeRecord.message
        )
    }
}

// MARK: - Ссылка на вынесенный крупный блоб (AC-7: Blob Offloading > 64 KB)

/// Легковесная ссылка на крупный текстовый или бинарный объект, вынесенный в `Sessions/<SessionUUID>/blobs/<sha256>.blob` (`AC-7`),
/// чтобы строки `events-<agentCode>.jsonl` оставались компактными и парсились за `O(1)`.
nonisolated public struct SessionBlobReference: Sendable, Equatable, Hashable, Codable {
    /// Криптографический `SHA-256` дайджест содержимого блоба в нижнем регистре (hex).
    public let sha256Hex: String
    /// Оригинальный размер данных в байтах.
    public let byteCount: Int
    /// Короткое превью текста (первые символы) для быстрого отображения без чтения блоба с диска.
    public let previewText: String

    public init(
        sha256Hex: String,
        byteCount: Int,
        previewText: String
    ) {
        self.sha256Hex = sha256Hex
        self.byteCount = max(0, byteCount)
        self.previewText = previewText
    }
}

// MARK: - Пакет инкапсулированного контекста для Саб-Агента (AC-8: Subagent Context Slice)

/// Строго ограниченный срез контекста, передаваемый от главного агента (`[MA]`) к саб-агенту (`[SA-1..3]`) (`AC-8`).
/// Гарантирует физическую инкапсуляцию чатов: саб-агент получает только цель задачи, список разрешённых относительных путей
/// и идентификатор родительского события, без доступа к полной истории диалога родителя.
nonisolated public struct SubagentContextSlice: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public let parentSessionID: UUID
    public let parentEventID: UUID
    public let parentActorTag: AgentActorTag
    public let targetSubagentTag: AgentActorTag
    public let taskGoal: String
    public let allowedRelativePaths: [String]
    public let isolatedWorktreePath: String?

    public init(
        id: UUID = UUID(),
        parentSessionID: UUID,
        parentEventID: UUID,
        parentActorTag: AgentActorTag = .mainAgent,
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        isolatedWorktreePath: String? = nil
    ) {
        self.id = id
        self.parentSessionID = parentSessionID
        self.parentEventID = parentEventID
        self.parentActorTag = parentActorTag
        self.targetSubagentTag = targetSubagentTag
        self.taskGoal = taskGoal
        self.allowedRelativePaths = allowedRelativePaths
        self.isolatedWorktreePath = isolatedWorktreePath
    }
}

// MARK: - Атомарное событие журнала сессии (AC-7, AC-8, AC-10: Append-Only Event Sourcing)

/// Тип полезной нагрузки события в `events-<agentCode>.jsonl` и шине `AgentEventBus`.
nonisolated public enum AgentSessionEventPayload: Sendable, Equatable, Hashable, Codable {
    /// Сессия инициализирована с указанным паспортом полномочий (`Scratch` или `Project`).
    case sessionStarted(authority: WorkspaceAuthority)
    /// Выполнен хук жизненного цикла (`SessionStart`, `UserPromptSubmit`, `PreToolUse` и т.д.).
    case hookExecuted(decision: AgentHookDecision, durationMilliseconds: Int)
    /// Пользователь отправил промпт (если текст превышает `64 KB`, полный текст выносится в `blobReference`).
    case userPromptSubmitted(promptPreview: String, blobReference: SessionBlobReference?)
    /// Агент сформировал ответ в рамках оффлайн-ядра.
    case agentResponseEmitted(responsePreview: String, blobReference: SessionBlobReference?)
    /// Запущен изолированный саб-агент с ограниченным срезом контекста (`AC-4`, `AC-8`).
    case subagentSpawned(contextSlice: SubagentContextSlice)
    /// Опубликована диагностическая запись для вкладки `Inspector -> Logs`.
    case logEmitted(record: AgentRuntimeLogRecord)
    /// Зафиксировано изменение файла рабочей области для вкладки `Inspector -> Changes`.
    case fileChanged(directoryPath: String, fileName: String, kind: AgentChangeKind, addedLines: Int, deletedLines: Int)
    /// Создан или прикреплён артефакт для вкладки `Inspector -> Artifacts` (`AC-3`, `AC-6`, `AC-7`, `AC-8`).
    case artifactProduced(
        fileName: String,
        kind: AgentArtifactKind,
        artifactFilePath: String? = nil,
        byteCount: Int = 0,
        sha256Hex: String? = nil
    )
    /// Удалён черновой прикреплённый артефакт до отправки промпта по кнопке `×` на чипсе в композере (`AC-6`, `AC-8`).
    case artifactRemoved(fileName: String, kind: AgentArtifactKind)
}

/// Неизменяемый конверт события сессии агента, сериализуемый как одна строка в `events-<agentCode>.jsonl` (`AC-7`).
nonisolated public struct AgentSessionEvent: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let timestamp: Date
    public let payload: AgentSessionEventPayload

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        actorTag: AgentActorTag,
        timestamp: Date = Date(),
        payload: AgentSessionEventPayload
    ) {
        self.id = id
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.timestamp = timestamp
        self.payload = payload
    }
}

// MARK: - Персистентные слепки состояния Workspace и Inspector для сессии чата (AC-2, AC-3, AC-4)

/// Сериализуемый слепок состояния колонки плиток (`InfoTileListState<InfoTileEntity>`):
/// хранит пользовательский порядок карточек (`Drag-and-Drop`), включённые булавки (`.configurable(isPinned: true)`) и выбранную карточку (`AC-3`).
nonisolated public struct SessionTileListSnapshot: Sendable, Equatable, Hashable, Codable {
    public var orderedTileIDs: [String]
    public var pinnedTileIDs: [String]
    public var selectedTileID: String?

    public init(
        orderedTileIDs: [String] = [],
        pinnedTileIDs: [String] = [],
        selectedTileID: String? = nil
    ) {
        self.orderedTileIDs = orderedTileIDs
        self.pinnedTileIDs = pinnedTileIDs
        self.selectedTileID = selectedTileID
    }
}

/// Сериализуемый слепок состояния конкретного агента (`[MA]`, `[SA-1..3]`) внутри `Workspace` для данного чата (`AC-3`).
nonisolated public struct SessionAgentWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    public var selectedTabRawValue: String
    /// Состояние колонок по ключу `[tabRawValue: [columnKindRawValue: SessionTileListSnapshot]]`.
    public var columnTilesByTabAndKind: [String: [String: SessionTileListSnapshot]]
    public var promptDraftText: String

    public init(
        selectedTabRawValue: String,
        columnTilesByTabAndKind: [String: [String: SessionTileListSnapshot]] = [:],
        promptDraftText: String = ""
    ) {
        self.selectedTabRawValue = selectedTabRawValue
        self.columnTilesByTabAndKind = columnTilesByTabAndKind
        self.promptDraftText = promptDraftText
    }
}

/// Полный сериализуемый слепок состояния центральной панели `Workspace`, привязанный к сессии разговора (`manifest.json` — `AC-2`, `AC-3`).
nonisolated public struct SessionWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    public var selectedAgentCode: String
    public var agentListSnapshot: SessionTileListSnapshot?
    public var agentsByCode: [String: SessionAgentWorkspaceSnapshot]
    /// Изолированные для данного чата цепочки моделей `[agentCode: [moduleRawValue: [modelUUID]]]` (`AC-2`).
    public var moduleChainsByAgent: [String: [String: [UUID]]]?
    /// Изолированные для данного чата явно отключённые пользователем идентификаторы харнеса `[agentCode: [harnessID]]` (`AC-6`, `AC-8`).
    public var disabledHarnessIDsByAgent: [String: [String]]?

    public init(
        selectedAgentCode: String = AgentActorTag.mainAgent.code,
        agentListSnapshot: SessionTileListSnapshot? = nil,
        agentsByCode: [String: SessionAgentWorkspaceSnapshot] = [:],
        moduleChainsByAgent: [String: [String: [UUID]]]? = nil,
        disabledHarnessIDsByAgent: [String: [String]]? = nil
    ) {
        self.selectedAgentCode = selectedAgentCode
        self.agentListSnapshot = agentListSnapshot
        self.agentsByCode = agentsByCode
        self.moduleChainsByAgent = moduleChainsByAgent
        self.disabledHarnessIDsByAgent = disabledHarnessIDsByAgent
    }
}

/// Полный сериализуемый слепок состояния правой панели `Inspector`, привязанный к сессии разговора (`manifest.json` — `AC-4`).
nonisolated public struct SessionInspectorSnapshot: Sendable, Equatable, Hashable, Codable {
    public var selectedTabRawValue: String
    public var selectedLogCriterionRawValue: String?
    public var selectedChangeCriterionRawValue: String?
    public var selectedArtifactCriterionRawValue: String?
    public var collapsedChangeDirectories: [String]
    public var collapsedArtifactCategories: [String]

    public init(
        selectedTabRawValue: String,
        selectedLogCriterionRawValue: String? = nil,
        selectedChangeCriterionRawValue: String? = nil,
        selectedArtifactCriterionRawValue: String? = nil,
        collapsedChangeDirectories: [String] = [],
        collapsedArtifactCategories: [String] = []
    ) {
        self.selectedTabRawValue = selectedTabRawValue
        self.selectedLogCriterionRawValue = selectedLogCriterionRawValue
        self.selectedChangeCriterionRawValue = selectedChangeCriterionRawValue
        self.selectedArtifactCriterionRawValue = selectedArtifactCriterionRawValue
        self.collapsedChangeDirectories = collapsedChangeDirectories
        self.collapsedArtifactCategories = collapsedArtifactCategories
    }
}

/// Контейнер дефолтного состояния сцены (`Workspace` + `Inspector`), сохраняемый в `~/.mcp-coop/config/workspace-scene-state.json`,
/// если пользователь кликает по элементам интерфейса до создания или при отсутствии активной сессии (`AC-6`).
nonisolated public struct PersistedSceneStateConfiguration: Sendable, Equatable, Hashable, Codable {
    public var workspaceSnapshot: SessionWorkspaceSnapshot?
    public var inspectorSnapshot: SessionInspectorSnapshot?

    public init(
        workspaceSnapshot: SessionWorkspaceSnapshot? = nil,
        inspectorSnapshot: SessionInspectorSnapshot? = nil
    ) {
        self.workspaceSnapshot = workspaceSnapshot
        self.inspectorSnapshot = inspectorSnapshot
    }
}

// MARK: - Манифест сессии разговора на диске (manifest.json)

/// Метаданные сессии разговора, хранящиеся в `Sessions/<SessionUUID>/manifest.json` для быстрого индексирования списка чатов в `Sidebar`
/// и полного восстановления состояния `Workspace` и `Inspector` данного чата (`AC-3`, `AC-4`, `AC-5`, `AC-6`).
nonisolated public struct AgentSessionManifest: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let sessionID: UUID
    public var title: String
    public let createdAt: Date
    public var updatedAt: Date
    public var authority: WorkspaceAuthority
    public var activeAgentCodes: [String]
    public var projectID: UUID?
    public var isPinned: Bool
    public var isArchived: Bool
    public var isUnread: Bool
    public var isCustomTitle: Bool
    public var workspaceSnapshot: SessionWorkspaceSnapshot?
    public var inspectorSnapshot: SessionInspectorSnapshot?

    public var id: UUID { sessionID }

    /// Возвращает `true`, если пользователь сохранил кастомное состояние `Workspace` или `Inspector` в рамках этой сессии (`AC-6`).
    public var hasCustomWorkspaceOrInspectorState: Bool {
        workspaceSnapshot != nil || inspectorSnapshot != nil
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID
        case title
        case createdAt
        case updatedAt
        case authority
        case activeAgentCodes
        case projectID
        case isPinned
        case isArchived
        case isUnread
        case isCustomTitle
        case workspaceSnapshot
        case inspectorSnapshot
    }

    public init(
        sessionID: UUID,
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        authority: WorkspaceAuthority,
        activeAgentCodes: [String] = [AgentActorTag.mainAgent.code],
        projectID: UUID? = nil,
        isPinned: Bool = false,
        isArchived: Bool = false,
        isUnread: Bool = false,
        isCustomTitle: Bool = false,
        workspaceSnapshot: SessionWorkspaceSnapshot? = nil,
        inspectorSnapshot: SessionInspectorSnapshot? = nil
    ) {
        self.sessionID = sessionID
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.authority = authority
        self.activeAgentCodes = activeAgentCodes
        self.projectID = projectID
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.isUnread = isUnread
        self.isCustomTitle = isCustomTitle
        self.workspaceSnapshot = workspaceSnapshot
        self.inspectorSnapshot = inspectorSnapshot
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.sessionID = try container.decode(UUID.self, forKey: .sessionID)
        self.title = try container.decode(String.self, forKey: .title)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        self.authority = try container.decode(WorkspaceAuthority.self, forKey: .authority)
        self.activeAgentCodes = try container.decodeIfPresent([String].self, forKey: .activeAgentCodes)
            ?? [AgentActorTag.mainAgent.code]
        self.projectID = try container.decodeIfPresent(UUID.self, forKey: .projectID)
        self.isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        self.isUnread = try container.decodeIfPresent(Bool.self, forKey: .isUnread) ?? false
        self.isCustomTitle = try container.decodeIfPresent(Bool.self, forKey: .isCustomTitle) ?? false
        self.workspaceSnapshot = try container.decodeIfPresent(SessionWorkspaceSnapshot.self, forKey: .workspaceSnapshot)
        self.inspectorSnapshot = try container.decodeIfPresent(SessionInspectorSnapshot.self, forKey: .inspectorSnapshot)
    }
}

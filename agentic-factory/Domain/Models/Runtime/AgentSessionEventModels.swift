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
    /// Создан или прикреплён артефакт для вкладки `Inspector -> Artifacts`.
    case artifactProduced(fileName: String, kind: AgentArtifactKind)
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

// MARK: - Манифест сессии разговора на диске (manifest.json)

/// Метаданные сессии разговора, хранящиеся в `Sessions/<SessionUUID>/manifest.json` для быстрого индексирования списка чатов в `Sidebar`.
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

    public var id: UUID { sessionID }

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
        isCustomTitle: Bool = false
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
    }
}

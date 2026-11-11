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
    public let targetContextNodeIDs: [String]
    public let resetContext: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case parentSessionID
        case parentEventID
        case parentActorTag
        case targetSubagentTag
        case taskGoal
        case allowedRelativePaths
        case isolatedWorktreePath
        case targetContextNodeIDs
        case resetContext
    }

    public init(
        id: UUID = UUID(),
        parentSessionID: UUID,
        parentEventID: UUID,
        parentActorTag: AgentActorTag = .mainAgent,
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        isolatedWorktreePath: String? = nil,
        targetContextNodeIDs: [String] = [],
        resetContext: Bool = false
    ) {
        self.id = id
        self.parentSessionID = parentSessionID
        self.parentEventID = parentEventID
        self.parentActorTag = parentActorTag
        self.targetSubagentTag = targetSubagentTag
        self.taskGoal = taskGoal
        self.allowedRelativePaths = allowedRelativePaths
        self.isolatedWorktreePath = isolatedWorktreePath
        self.targetContextNodeIDs = targetContextNodeIDs
        self.resetContext = resetContext
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.parentSessionID = try container.decode(UUID.self, forKey: .parentSessionID)
        self.parentEventID = try container.decode(UUID.self, forKey: .parentEventID)
        self.parentActorTag = try container.decodeIfPresent(AgentActorTag.self, forKey: .parentActorTag) ?? .mainAgent
        self.targetSubagentTag = try container.decode(AgentActorTag.self, forKey: .targetSubagentTag)
        self.taskGoal = try container.decode(String.self, forKey: .taskGoal)
        self.allowedRelativePaths = try container.decodeIfPresent([String].self, forKey: .allowedRelativePaths) ?? []
        self.isolatedWorktreePath = try container.decodeIfPresent(String.self, forKey: .isolatedWorktreePath)
        self.targetContextNodeIDs = try container.decodeIfPresent([String].self, forKey: .targetContextNodeIDs) ?? []
        self.resetContext = try container.decodeIfPresent(Bool.self, forKey: .resetContext) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(parentSessionID, forKey: .parentSessionID)
        try container.encode(parentEventID, forKey: .parentEventID)
        try container.encode(parentActorTag, forKey: .parentActorTag)
        try container.encode(targetSubagentTag, forKey: .targetSubagentTag)
        try container.encode(taskGoal, forKey: .taskGoal)
        try container.encode(allowedRelativePaths, forKey: .allowedRelativePaths)
        try container.encodeIfPresent(isolatedWorktreePath, forKey: .isolatedWorktreePath)
        if !targetContextNodeIDs.isEmpty {
            try container.encode(targetContextNodeIDs, forKey: .targetContextNodeIDs)
        }
        if resetContext {
            try container.encode(resetContext, forKey: .resetContext)
        }
    }
}

// MARK: - Атомарное событие журнала сессии (AC-7, AC-8, AC-10: Append-Only Event Sourcing)

/// Тип полезной нагрузки события в `events-<agentCode>.jsonl` и шине `AgentEventBus`.
nonisolated public enum AgentSessionEventPayload: Sendable, Equatable, Hashable, Codable {
    /// Сессия инициализирована с указанным паспортом полномочий (`Scratch` или `Project`).
    case sessionStarted(authority: WorkspaceAuthority)
    /// Выполнен хук жизненного цикла (`SessionStart`, `UserPromptSubmit`, `PreToolUse` и т.д.).
    case hookExecuted(decision: AgentHookDecision, durationMilliseconds: Int)
    /// Пользователь отправил промпт (если текст превышает `64 KB`, полный текст выносится в `blobReference`, вложения в `attachments`).
    case userPromptSubmitted(
        promptPreview: String,
        blobReference: SessionBlobReference?,
        attachments: [AgentArtifactItem] = [],
        slashCommandSlug: String? = nil,
        mentions: [AtMentionAttachment] = []
    )
    /// Агент сформировал ответ в рамках оффлайн-ядра с детальными шагами исполнения и таймингом.
    case agentResponseEmitted(
        responsePreview: String,
        blobReference: SessionBlobReference?,
        steps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        grillQuestion: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlan: Bool = false
    )
    /// Запущен изолированный саб-агент с ограниченным срезом контекста (`AC-4`, `AC-8`).
    case subagentSpawned(contextSlice: SubagentContextSlice)
    /// Изменено состояние жизненного цикла резидентного саб-агента или сброшена его память (`AC-3`, `AC-6`).
    case subagentStateChanged(state: SubagentLifecycleState, resetMemory: Bool)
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
    /// Записан изолированный обмен внутри когнитивной ветки (`[DEC]` или `[EXC]`) для сохранения памяти узла между ходами и синхронного отката `Undo` (`SDD AC-5, AC-6`).
    case cognitiveBranchTurnRecorded(
        module: AgentModelModuleKind,
        requestPreview: String,
        requestBlobReference: SessionBlobReference? = nil,
        responsePreview: String,
        responseBlobReference: SessionBlobReference? = nil
    )
    /// Зафиксирован семантический чекпоинт сжатия истории сессии `/compact` (`SDD AC-10`).
    case contextCompacted(summary: ContextCompactionSummaryMetadata)

    private enum CodingKeys: String, CodingKey {
        case sessionStarted
        case hookExecuted
        case userPromptSubmitted
        case agentResponseEmitted
        case subagentSpawned
        case subagentStateChanged
        case logEmitted
        case fileChanged
        case artifactProduced
        case artifactRemoved
        case cognitiveBranchTurnRecorded
        case contextCompacted
    }

    private enum SessionStartedKeys: String, CodingKey {
        case authority
    }

    private enum HookExecutedKeys: String, CodingKey {
        case decision
        case durationMilliseconds
    }

    private enum UserPromptSubmittedKeys: String, CodingKey {
        case promptPreview
        case blobReference
        case attachments
        case slashCommandSlug
        case mentions
    }

    private enum AgentResponseEmittedKeys: String, CodingKey {
        case responsePreview
        case blobReference
        case steps
        case totalDurationMilliseconds
        case hasFileChangesInTurn
        case grillQuestion
        case hasActionablePlan
    }

    private enum SubagentSpawnedKeys: String, CodingKey {
        case contextSlice
    }

    private enum SubagentStateChangedKeys: String, CodingKey {
        case state
        case resetMemory
    }

    private enum LogEmittedKeys: String, CodingKey {
        case record
    }

    private enum FileChangedKeys: String, CodingKey {
        case directoryPath
        case fileName
        case kind
        case addedLines
        case deletedLines
    }

    private enum ArtifactProducedKeys: String, CodingKey {
        case fileName
        case kind
        case artifactFilePath
        case byteCount
        case sha256Hex
    }

    private enum ArtifactRemovedKeys: String, CodingKey {
        case fileName
        case kind
    }

    private enum CognitiveBranchTurnRecordedKeys: String, CodingKey {
        case module
        case requestPreview
        case requestBlobReference
        case responsePreview
        case responseBlobReference
    }

    private enum ContextCompactedKeys: String, CodingKey {
        case summary
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .sessionStarted(authority):
            var nested = container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            try nested.encode(authority, forKey: .authority)

        case let .hookExecuted(decision, durationMilliseconds):
            var nested = container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            try nested.encode(decision, forKey: .decision)
            try nested.encode(durationMilliseconds, forKey: .durationMilliseconds)

        case let .userPromptSubmitted(promptPreview, blobReference, attachments, slashCommandSlug, mentions):
            var nested = container.nestedContainer(keyedBy: UserPromptSubmittedKeys.self, forKey: .userPromptSubmitted)
            try nested.encode(promptPreview, forKey: .promptPreview)
            try nested.encodeIfPresent(blobReference, forKey: .blobReference)
            if !attachments.isEmpty {
                try nested.encode(attachments, forKey: .attachments)
            }
            try nested.encodeIfPresent(slashCommandSlug, forKey: .slashCommandSlug)
            if !mentions.isEmpty {
                try nested.encode(mentions, forKey: .mentions)
            }

        case let .agentResponseEmitted(responsePreview, blobReference, steps, totalDurationMilliseconds, hasFileChangesInTurn, grillQuestion, hasActionablePlan):
            var nested = container.nestedContainer(keyedBy: AgentResponseEmittedKeys.self, forKey: .agentResponseEmitted)
            try nested.encode(responsePreview, forKey: .responsePreview)
            try nested.encodeIfPresent(blobReference, forKey: .blobReference)
            if !steps.isEmpty {
                try nested.encode(steps, forKey: .steps)
            }
            try nested.encodeIfPresent(totalDurationMilliseconds, forKey: .totalDurationMilliseconds)
            if hasFileChangesInTurn {
                try nested.encode(hasFileChangesInTurn, forKey: .hasFileChangesInTurn)
            }
            try nested.encodeIfPresent(grillQuestion, forKey: .grillQuestion)
            if hasActionablePlan {
                try nested.encode(hasActionablePlan, forKey: .hasActionablePlan)
            }

        case let .subagentSpawned(contextSlice):
            var nested = container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            try nested.encode(contextSlice, forKey: .contextSlice)

        case let .subagentStateChanged(state, resetMemory):
            var nested = container.nestedContainer(keyedBy: SubagentStateChangedKeys.self, forKey: .subagentStateChanged)
            try nested.encode(state, forKey: .state)
            if resetMemory {
                try nested.encode(resetMemory, forKey: .resetMemory)
            }

        case let .logEmitted(record):
            var nested = container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            try nested.encode(record, forKey: .record)

        case let .fileChanged(directoryPath, fileName, kind, addedLines, deletedLines):
            var nested = container.nestedContainer(keyedBy: FileChangedKeys.self, forKey: .fileChanged)
            try nested.encode(directoryPath, forKey: .directoryPath)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)
            try nested.encode(addedLines, forKey: .addedLines)
            try nested.encode(deletedLines, forKey: .deletedLines)

        case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
            var nested = container.nestedContainer(keyedBy: ArtifactProducedKeys.self, forKey: .artifactProduced)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)
            try nested.encodeIfPresent(artifactFilePath, forKey: .artifactFilePath)
            try nested.encode(byteCount, forKey: .byteCount)
            try nested.encodeIfPresent(sha256Hex, forKey: .sha256Hex)

        case let .artifactRemoved(fileName, kind):
            var nested = container.nestedContainer(keyedBy: ArtifactRemovedKeys.self, forKey: .artifactRemoved)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)

        case let .cognitiveBranchTurnRecorded(module, requestPreview, requestBlobRef, responsePreview, responseBlobRef):
            var nested = container.nestedContainer(keyedBy: CognitiveBranchTurnRecordedKeys.self, forKey: .cognitiveBranchTurnRecorded)
            try nested.encode(module, forKey: .module)
            try nested.encode(requestPreview, forKey: .requestPreview)
            try nested.encodeIfPresent(requestBlobRef, forKey: .requestBlobReference)
            try nested.encode(responsePreview, forKey: .responsePreview)
            try nested.encodeIfPresent(responseBlobRef, forKey: .responseBlobReference)

        case let .contextCompacted(summary):
            var nested = container.nestedContainer(keyedBy: ContextCompactedKeys.self, forKey: .contextCompacted)
            try nested.encode(summary, forKey: .summary)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.sessionStarted) {
            let nested = try container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            let authority = try nested.decode(WorkspaceAuthority.self, forKey: .authority)
            self = .sessionStarted(authority: authority)
        } else if container.contains(.hookExecuted) {
            let nested = try container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            let decision = try nested.decode(AgentHookDecision.self, forKey: .decision)
            let duration = try nested.decode(Int.self, forKey: .durationMilliseconds)
            self = .hookExecuted(decision: decision, durationMilliseconds: duration)
        } else if container.contains(.userPromptSubmitted) {
            let nested = try container.nestedContainer(keyedBy: UserPromptSubmittedKeys.self, forKey: .userPromptSubmitted)
            let promptPreview = try nested.decode(String.self, forKey: .promptPreview)
            let blobReference = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference)
            let attachments = try nested.decodeIfPresent([AgentArtifactItem].self, forKey: .attachments) ?? []
            let slashCommandSlug = try nested.decodeIfPresent(String.self, forKey: .slashCommandSlug)
            let mentions = try nested.decodeIfPresent([AtMentionAttachment].self, forKey: .mentions) ?? []
            self = .userPromptSubmitted(
                promptPreview: promptPreview,
                blobReference: blobReference,
                attachments: attachments,
                slashCommandSlug: slashCommandSlug,
                mentions: mentions
            )
        } else if container.contains(.agentResponseEmitted) {
            let nested = try container.nestedContainer(keyedBy: AgentResponseEmittedKeys.self, forKey: .agentResponseEmitted)
            let responsePreview = try nested.decode(String.self, forKey: .responsePreview)
            let blobReference = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference)
            let steps = try nested.decodeIfPresent([ConversationAgentStepItem].self, forKey: .steps) ?? []
            let totalDuration = try nested.decodeIfPresent(Int.self, forKey: .totalDurationMilliseconds)
            let hasFileChanges = try nested.decodeIfPresent(Bool.self, forKey: .hasFileChangesInTurn) ?? false
            let grillQuestion = try nested.decodeIfPresent(InteractiveGrillQuestionPayload.self, forKey: .grillQuestion)
            let hasActionablePlan = try nested.decodeIfPresent(Bool.self, forKey: .hasActionablePlan) ?? false
            self = .agentResponseEmitted(
                responsePreview: responsePreview,
                blobReference: blobReference,
                steps: steps,
                totalDurationMilliseconds: totalDuration,
                hasFileChangesInTurn: hasFileChanges,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan
            )
        } else if container.contains(.subagentSpawned) {
            let nested = try container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            let contextSlice = try nested.decode(SubagentContextSlice.self, forKey: .contextSlice)
            self = .subagentSpawned(contextSlice: contextSlice)
        } else if container.contains(.subagentStateChanged) {
            let nested = try container.nestedContainer(keyedBy: SubagentStateChangedKeys.self, forKey: .subagentStateChanged)
            let state = try nested.decode(SubagentLifecycleState.self, forKey: .state)
            let resetMemory = try nested.decodeIfPresent(Bool.self, forKey: .resetMemory) ?? false
            self = .subagentStateChanged(state: state, resetMemory: resetMemory)
        } else if container.contains(.logEmitted) {
            let nested = try container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            let record = try nested.decode(AgentRuntimeLogRecord.self, forKey: .record)
            self = .logEmitted(record: record)
        } else if container.contains(.fileChanged) {
            let nested = try container.nestedContainer(keyedBy: FileChangedKeys.self, forKey: .fileChanged)
            let directoryPath = try nested.decode(String.self, forKey: .directoryPath)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentChangeKind.self, forKey: .kind)
            let addedLines = try nested.decode(Int.self, forKey: .addedLines)
            let deletedLines = try nested.decode(Int.self, forKey: .deletedLines)
            self = .fileChanged(directoryPath: directoryPath, fileName: fileName, kind: kind, addedLines: addedLines, deletedLines: deletedLines)
        } else if container.contains(.artifactProduced) {
            let nested = try container.nestedContainer(keyedBy: ArtifactProducedKeys.self, forKey: .artifactProduced)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentArtifactKind.self, forKey: .kind)
            let artifactFilePath = try nested.decodeIfPresent(String.self, forKey: .artifactFilePath)
            let byteCount = try nested.decodeIfPresent(Int.self, forKey: .byteCount) ?? 0
            let sha256Hex = try nested.decodeIfPresent(String.self, forKey: .sha256Hex)
            self = .artifactProduced(fileName: fileName, kind: kind, artifactFilePath: artifactFilePath, byteCount: byteCount, sha256Hex: sha256Hex)
        } else if container.contains(.artifactRemoved) {
            let nested = try container.nestedContainer(keyedBy: ArtifactRemovedKeys.self, forKey: .artifactRemoved)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentArtifactKind.self, forKey: .kind)
            self = .artifactRemoved(fileName: fileName, kind: kind)
        } else if container.contains(.cognitiveBranchTurnRecorded) {
            let nested = try container.nestedContainer(keyedBy: CognitiveBranchTurnRecordedKeys.self, forKey: .cognitiveBranchTurnRecorded)
            let module = try nested.decode(AgentModelModuleKind.self, forKey: .module)
            let requestPreview = try nested.decode(String.self, forKey: .requestPreview)
            let requestBlobRef = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .requestBlobReference)
            let responsePreview = try nested.decode(String.self, forKey: .responsePreview)
            let responseBlobRef = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .responseBlobReference)
            self = .cognitiveBranchTurnRecorded(
                module: module,
                requestPreview: requestPreview,
                requestBlobReference: requestBlobRef,
                responsePreview: responsePreview,
                responseBlobReference: responseBlobRef
            )
        } else if container.contains(.contextCompacted) {
            let nested = try container.nestedContainer(keyedBy: ContextCompactedKeys.self, forKey: .contextCompacted)
            let summary = try nested.decode(ContextCompactionSummaryMetadata.self, forKey: .summary)
            self = .contextCompacted(summary: summary)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: Self.unknownPayloadErrorDescription
                )
            )
        }
    }

    private static let unknownPayloadErrorDescription = "Unknown AgentSessionEventPayload case"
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
    /// Активный липкий режим Slash-команды (`Sticky Read-Only` для `/plan` или `/grill-me`) по коду агента (`AC-5`).
    public var activeStickyModeByAgent: [String: SessionStickySlashMode]?
    /// Изолированный локальный режим разрешений терминала для данной сессии чата (`SDD con-runtime-local-permissions AC-1`, `AC-8`).
    public var localPermissionMode: AgentLocalPermissionMode?

    public init(
        selectedAgentCode: String = AgentActorTag.mainAgent.code,
        agentListSnapshot: SessionTileListSnapshot? = nil,
        agentsByCode: [String: SessionAgentWorkspaceSnapshot] = [:],
        moduleChainsByAgent: [String: [String: [UUID]]]? = nil,
        disabledHarnessIDsByAgent: [String: [String]]? = nil,
        activeStickyModeByAgent: [String: SessionStickySlashMode]? = nil,
        localPermissionMode: AgentLocalPermissionMode? = nil
    ) {
        self.selectedAgentCode = selectedAgentCode
        self.agentListSnapshot = agentListSnapshot
        self.agentsByCode = agentsByCode
        self.moduleChainsByAgent = moduleChainsByAgent
        self.disabledHarnessIDsByAgent = disabledHarnessIDsByAgent
        self.activeStickyModeByAgent = activeStickyModeByAgent
        self.localPermissionMode = localPermissionMode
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

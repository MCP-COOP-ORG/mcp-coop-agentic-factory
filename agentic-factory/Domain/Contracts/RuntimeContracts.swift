//
//  RuntimeContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты ядра рантайма, файловой границы, песочницы процессов, диспетчера хуков, JSONL-хранилища и индексатора личной базы знаний (SDD AC-1..AC-10 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - AC-1, AC-2, AC-3: Контракты провайдера Scratch-сессий, паспортов проектов и валидации файловой границы

/// Контракт подготовки, повышения (`promote`) и очистки изолированных `Scratch`-директорий (`~/.mcp-coop/sandbox/scratch/<sessionID>` — `AC-1`).
nonisolated public protocol ScratchWorkspaceProviding: Sendable {
    func provisionScratchWorkspace(sessionID: UUID) throws(SandboxExecutionError) -> WorkspaceAuthority
    func promoteScratchToProject(
        authority: WorkspaceAuthority,
        targetProjectURL: URL,
        bookmarkData: Data?
    ) throws(SandboxExecutionError) -> WorkspaceAuthority
    @discardableResult
    func cleanupEmptyScratchDirectoryIfNeeded(for authority: WorkspaceAuthority) -> Bool
}

/// Контракт персистентного хранения паспортов подключённых проектов (`~/.mcp-coop/config/projects/<id>.json` — `AC-1`, `AC-2`).
nonisolated public protocol ProjectConfigStoring: Sendable {
    func saveProjectConfig(_ config: ProjectResourceConfig) throws
    func loadProjectConfig(id: UUID) throws -> ProjectResourceConfig?
    func loadAllProjectConfigs() throws -> [ProjectResourceConfig]
    func deleteProjectConfig(id: UUID) throws
    func findProjectConfig(matchingRootPath canonicalPath: String) throws -> ProjectResourceConfig?
}

/// Контракт канонизации путей и защиты границ рабочей области от выхода за пределы корня (`../../`),
/// симлинк-побегов и записи в защищённые пути (`.git/hooks`, `.git/config`, `.agents`, `.env*` — `AC-2`, `AC-3`).
nonisolated public protocol WorkspaceBoundaryValidating: Sendable {
    /// Разрешает симлинки, канонизирует путь и проверяет допустимость операции `intent` внутри `authority`.
    func validatePath(
        _ candidateURL: URL,
        intent: WorkspaceAccessIntent,
        authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> URL
}

// MARK: - AC-4: Контракт изоляции файловых снапшотов для саб-агентов (git worktree / APFS clonefile)

/// Дескриптор изолированной рабочей копии для саб-агента (`[SA-1..3]`).
nonisolated public struct IsolatedWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    public enum Mechanism: String, Sendable, Equatable, Hashable, Codable {
        case gitWorktree
        case apfsCopyOnWrite
    }

    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let snapshotDirectoryPath: String
    public let mechanism: Mechanism

    public var snapshotDirectoryURL: URL {
        URL(fileURLWithPath: snapshotDirectoryPath, isDirectory: true)
    }

    public init(
        sessionID: UUID,
        actorTag: AgentActorTag,
        snapshotDirectoryURL: URL,
        mechanism: Mechanism
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.snapshotDirectoryPath = snapshotDirectoryURL.path
        self.mechanism = mechanism
    }
}

/// Контракт создания и очистки изолированных рабочих копий для сессий и параллельных саб-агентов (`AC-3`, `AC-4`).
nonisolated public protocol WorkspaceSnapshotting: Sendable {
    func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot

    func removeSnapshot(_ snapshot: IsolatedWorkspaceSnapshot) async throws(SandboxExecutionError)

    /// Определяет, является ли папка проекта Git-репозиторием, и возвращает имя текущей ветки (`main` и т.д. — `AC-2`, `AC-3`).
    func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?)
}

public extension WorkspaceSnapshotting {
    func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?) {
        (false, nil)
    }
}

// MARK: - AC-4, AC-5: Контракт безопасного сканирования изменений рабочей области (Inspector -> Changes)

/// Типизированное диагностическое предупреждение безопасности при сканировании рабочей области (`AC-5`).
nonisolated public enum WorkspaceChangeSecurityWarning: Sendable, Equatable, Hashable {
    /// Обнаружена модификация защищённого пути (`.git/hooks`, `.git/config`, `.agents`, `.env*` — `CVE-2026-48124`).
    case protectedPathModified(relativePath: String)
    /// Заблокирована попытка выхода симлинка или пути за пределы канонического корня рабочей области.
    case symlinkEscapeBlocked(path: String)
}

/// Результат безопасного сканирования изменений рабочей области сессии (`WorkspaceChangesScanning` — `AC-4`, `AC-5`, `AC-9`).
nonisolated public struct WorkspaceChangesScanResult: Sendable, Equatable {
    /// Детерминированный список обнаруженных изменённых файлов внутри рабочей области сессии.
    public let changedFiles: [AgentChangedFileItem]
    /// Список незапушенных локальных коммитов Git в порядке от новейшего к более старым (`HEAD` сверху — `AC-9`, `AC-10`).
    public let unpushedCommits: [AgentUnpushedCommitItem]
    /// Обнаруженное имя активной Git-ветки (если рабочая область является Git-репозиторием).
    public let detectedBranchName: String?
    /// Является ли рабочая область Git-репозиторием (или `git worktree`).
    public let isGitRepository: Bool
    /// Диагностические предупреждения безопасности (попытки `Symlink Escape` или модификации `ProtectedPathPolicy` — `AC-5`).
    public let securityWarnings: [WorkspaceChangeSecurityWarning]

    public init(
        changedFiles: [AgentChangedFileItem] = [],
        unpushedCommits: [AgentUnpushedCommitItem] = [],
        detectedBranchName: String? = nil,
        isGitRepository: Bool = false,
        securityWarnings: [WorkspaceChangeSecurityWarning] = []
    ) {
        self.changedFiles = changedFiles
        self.unpushedCommits = unpushedCommits
        self.detectedBranchName = detectedBranchName
        self.isGitRepository = isGitRepository
        self.securityWarnings = securityWarnings
    }
}

/// Контракт безопасного сканера изменённых файлов рабочей области для вкладки `Inspector -> Changes` (`AC-4`, `AC-5`).
nonisolated public protocol WorkspaceChangesScanning: Sendable {
    func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult
}

/// Контракт построения структурированных документов диффа (`AgentFileDiffDocument`) для модального просмотрщика изменений (`AC-1`, `AC-3`).
nonisolated public protocol WorkspaceFileDiffProviding: Sendable {
    func buildDiffDocument(
        for fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> AgentFileDiffDocument

    func buildDiffDocuments(
        for files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> [AgentFileDiffDocument]
}

/// Контракт безопасного точечного и полного отката незакоммиченных изменений в рабочей области (`Revert File` / `Revert All Changes` — `AC-5`).
nonisolated public protocol WorkspaceChangesReverting: Sendable {
    @discardableResult
    func revertFile(
        _ fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> Bool

    @discardableResult
    func revertAllFiles(
        _ files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> Int
}

/// Контракт обнаружения и мульти-форматного парсинга глобального (`~/.mcp-coop/`) и локального (папка проекта) харнеса (`Rules`, `Skills`, `Hooks`, `MCP` — `AC-1 .. AC-5`).
nonisolated public protocol WorkspaceHarnessScanning: Sendable {
    func scanHarness(
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL
    ) -> HarnessCatalogSnapshot
}

// MARK: - AC-3, AC-4, AC-6, AC-7: Контракт Zero-Trust карантинного хранилища артефактов сессии (SessionArtifactStoring)

/// Результат пакетного прикрепления или сканирования артефактов сессии (`SessionArtifactStoring` — `AC-3`, `AC-4`, `AC-6`, `AC-7`).
nonisolated public struct SessionArtifactIngestResult: Sendable, Equatable {
    /// Успешно прошедшие валидацию и сохранённые в карантин `artifacts/` записи.
    public let acceptedArtifacts: [AgentArtifactItem]
    /// Диагностические предупреждения безопасности по отклонённым файлам (симлинки, секреты, превышение лимита `10 MB`).
    public let securityWarnings: [AgentArtifactSecurityWarning]

    public init(
        acceptedArtifacts: [AgentArtifactItem] = [],
        securityWarnings: [AgentArtifactSecurityWarning] = []
    ) {
        self.acceptedArtifacts = acceptedArtifacts
        self.securityWarnings = securityWarnings
    }
}

/// Контракт карантинного хранения и обнаружения артефактов сессии в `~/.mcp-coop/sessions/<sessionID>/artifacts/` (`AC-3`, `AC-4`, `AC-6`, `AC-7`).
/// Гарантирует права `0o700` на папки, `0o600` на файлы (снятие бита `+x`), отказ на симлинках (`lstat`) и блокировку секретов.
nonisolated public protocol SessionArtifactStoring: Sendable {
    /// Проверяет выбранные пользователем внешние файлы (`+ Add Context`), копирует безопасные файлы в карантин сессии `0o700`/`0o600` и возвращает результат.
    func ingestExternalFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult

    /// Сохраняет сгенерированный агентом текстовый или бинарный артефакт (`Plans`, `Walkthroughs`, `Images`, `Attached Files`) в карантин сессии `0o700`/`0o600`.
    func storeGeneratedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        data: Data,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) throws -> AgentArtifactItem

    /// Автоматически распознаёт и сохраняет выходные артефакты (`implementation_plan.md`, `walkthrough.md`) из текста ответа агента (`AC-7`).
    func extractAndStoreResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> [AgentArtifactItem]

    /// Удаляет файл артефакта из карантина сессии (например, при нажатии `×` на чипсе в композере до отправки промпта — `AC-6`).
    @discardableResult
    func removeArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        sessionID: UUID
    ) -> Bool

    /// Сканирует карантин `~/.mcp-coop/sessions/<sessionID>/artifacts/` и (опционально) канонические файлы планов/отчётов рабочей области (`AC-7`, `AC-8`).
    func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult

    /// Формирует безопасный текстовый блок контекста по прикреплённым артефактам (`<= 64 KB` UTF-8 на текстовый файл, метаданные для изображений) для инжекции в запрос к LLM (`AC-6`).
    func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String

    /// Читает и кодирует прикреплённые изображения (`item.kind == .image`) из карантина сессии в `base64` для отправки в мультимодальный Vision API LLM (`AC-6`).
    func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment]
}

// MARK: - AC-5, AC-6: Контракт двухуровневой песочницы исполнения процессов

/// Контракт изолированного запуска дочерних процессов (`Seatbelt` + точка расширения `Micro-VM` — `AC-5`, `AC-6`).
nonisolated public protocol SandboxExecuting: Sendable {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult
}

nonisolated public extension SandboxExecuting {
    /// Обратно-совместимый мост для моков и бэкендов, не использующих прокси-эндпоинт напрямую (`OCP`).
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(command: command, authority: authority)
    }
}

// MARK: - AC-9: Контракт диспетчера двойного контура хуков

/// Контракт прогона цепочки активных хуков (`Built-in Swift` + `SHA-256 Verified External Script` — `AC-9`).
nonisolated public protocol AgentHookDispatching: Sendable {
    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision]
}

// MARK: - AC-7: Контракт персистентного Append-Only JSONL хранилища сессий

/// Контракт записи и чтения событий сессии с разделением файлов по каждому агенту (`events-<agentCode>.jsonl` — `AC-7`).
nonisolated public protocol SessionEventStoring: Sendable {
    /// Инициализирует или обновляет `manifest.json` сессии на диске.
    func saveManifest(_ manifest: AgentSessionManifest) async throws

    /// Загружает манифест существующей сессии.
    func loadManifest(sessionID: UUID) async throws -> AgentSessionManifest?

    /// Загружает все манифесты сессий из `~/.mcp-coop/sessions/`, отсортированные по закреплению (`isPinned`) и дате обновления (`updatedAt`).
    func loadAllManifests() async throws -> [AgentSessionManifest]

    /// Удаляет директорию сессии `<sessionsRootURL>/<sessionID.uuidString>` с диска.
    func deleteSession(sessionID: UUID) async throws

    /// Дописывает событие в конец файла `events-<agentCode>.jsonl` (`O(1) append-only`).
    func appendEvent(_ event: AgentSessionEvent) async throws

    /// Инкрементально создаёт или обновляет событие по `event.id` в `events-<agentCode>.jsonl` (для пошагового Crash-Safe сохранения активного хода агента — `AC-8`).
    func upsertEvent(_ event: AgentSessionEvent) async throws

    /// Загружает упорядоченную историю событий конкретного агента в рамках сессии (для детерминированного Replay).
    func loadEvents(sessionID: UUID, actorTag: AgentActorTag) async throws -> [AgentSessionEvent]

    /// Сохраняет крупный текстовый блок (`> 64 KB`) в `blobs/<sha256>.blob` или возвращает `nil`, если размер меньше порога.
    func offloadBlobIfNeeded(text: String, sessionID: UUID) async throws -> SessionBlobReference?

    /// Загружает полный текст вынесенного блоба (`> 64 KB`) по ссылке `reference` или возвращает `nil`, если блоб недоступен.
    func loadBlobText(reference: SessionBlobReference, sessionID: UUID) async throws -> String?

    /// Обрезает журнал событий `events-<agentCode>.jsonl`, удаляя событие `eventID` и все последующие за ним события (`AC-3`).
    /// Возвращает массив удалённых событий.
    @discardableResult
    func truncateEventsFrom(
        eventID: UUID,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> [AgentSessionEvent]

    /// Возвращает канонический URL директории сессии на диске (`AC-3`).
    func sessionDirectoryURL(for sessionID: UUID) -> URL
}

// MARK: - AC-8: CQRS-контракт подписчика личной базы знаний пользователя

/// Точка расширения (`CQRS Sink`) для будущей персональной базы знаний пользователя (`SQLite FTS5 / Vector / Graph DB` — `AC-8`).
/// Позволяет индексировать события из `AgentEventBus` в фоновом режиме без изменения ядра `AgentKernel` и `JSONLSessionEventStore`.
nonisolated public struct KnowledgeBaseIndexingSink: Sendable {
    public let id: String
    public let onEvent: @Sendable (AgentSessionEvent) async -> Void

    public init(
        id: String,
        onEvent: @escaping @Sendable (AgentSessionEvent) async -> Void
    ) {
        self.id = id
        self.onEvent = onEvent
    }
}

// MARK: - AC-2, AC-3, AC-5: Контракты каталога моделей, манифестов агентов, Keychain-хранилища ключей и потокового клиента

/// Контракт персистентного хранения конфигурации каталога манифестов агентов (`~/.mcp-coop/config/agents.json` — `AC-3`).
nonisolated public protocol AgentCatalogStoring: Sendable {
    func loadCatalogConfiguration() throws -> AgentCatalogConfiguration
    func saveCatalogConfiguration(_ configuration: AgentCatalogConfiguration) throws
}

/// Контракт персистентного хранения конфигурации каталога моделей и цепочек модулей агентов (`~/.mcp-coop/config/models.json` — `AC-2`).
nonisolated public protocol LLMModelCatalogStoring: Sendable {
    func loadCatalogConfiguration() throws -> LLMModelCatalogConfiguration
    func saveCatalogConfiguration(_ configuration: LLMModelCatalogConfiguration) throws
}

/// Контракт безопасного хранения API-ключей в macOS Keychain (`AC-2`).
nonisolated public protocol LLMKeychainStoring: Sendable {
    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws
    func loadAPIKey(forModelID modelID: UUID) throws -> String?
    func deleteAPIKey(forModelID modelID: UUID) throws
}

/// Контракт клиента потокового вывода ответов LLM по протоколам SSE (`OpenAI-compatible` / `Anthropic Messages` — `AC-3`, `AC-5`).
nonisolated public protocol LLMStreamingClientProtocol: Sendable {
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error>
    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error>
}

nonisolated public extension LLMStreamingClientProtocol {
    /// Дефолтный мост для моков и клиентов, возвращающих только текстовые чанки (`OCP`).
    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let baseStream = streamChat(request: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await chunk in baseStream {
                        continuation.yield(.textDelta(chunk))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
}

/// Контракт негенеративного клиента System One `Decisions API` (`gemini-decision-1` / OpenRouter `/api/alpha/decisions` — `0` выходных токенов, `SDD con-runtime-decisions-api AC-1`).
nonisolated public protocol LLMDecisionsClientProtocol: Sendable {
    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse
}

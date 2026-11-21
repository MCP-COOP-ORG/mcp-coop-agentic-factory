// ABOUTME: Domain/Contracts/RuntimeContracts.swift
// ROLE: Чистые сервисные контракты ядра рантайма, файловой границы, песочницы, хранилища и LLM-клиентов.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Модуль Domain (Contracts) пакета AgenticFactoryKit.

package import Foundation

// MARK: - Провайдер Scratch-сессий, паспорта проектов и валидация границы

/// Контракт подготовки, повышения и очистки изолированных Scratch-директорий.
package protocol ScratchWorkspaceProviding: Sendable {
    func provisionScratchWorkspace(sessionID: UUID) throws(SandboxExecutionError) -> WorkspaceAuthority
    func promoteScratchToProject(
        authority: WorkspaceAuthority,
        targetProjectURL: URL,
        bookmarkData: Data?
    ) throws(SandboxExecutionError) -> WorkspaceAuthority
    @discardableResult
    func cleanupEmptyScratchDirectoryIfNeeded(for authority: WorkspaceAuthority) -> Bool
}

/// Контракт персистентного хранения конфигураций проектов.
package protocol ProjectConfigStoring: Sendable {
    func saveProjectConfig(_ config: ProjectResourceConfig) throws
    func loadProjectConfig(id: UUID) throws -> ProjectResourceConfig?
    func loadAllProjectConfigs() throws -> [ProjectResourceConfig]
    func deleteProjectConfig(id: UUID) throws
    func findProjectConfig(matchingRootPath canonicalPath: String) throws -> ProjectResourceConfig?
}

/// Контракт канонизации путей и защиты границ рабочей области.
package protocol WorkspaceBoundaryValidating: Sendable {
    func validatePath(
        _ candidateURL: URL,
        intent: WorkspaceAccessIntent,
        authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> URL
}

// MARK: - Изоляция файловых снапшотов для саб-агентов

/// Дескриптор изолированной рабочей копии для саб-агента.
package struct IsolatedWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    package enum Mechanism: String, Sendable, Equatable, Hashable, Codable {
        case gitWorktree
        case apfsCopyOnWrite
    }

    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let snapshotDirectoryPath: String
    package let mechanism: Mechanism

    package var snapshotDirectoryURL: URL {
        URL(fileURLWithPath: snapshotDirectoryPath, isDirectory: true)
    }

    package init(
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

/// Контракт создания и очистки изолированных рабочих копий для параллельных агентов.
package protocol WorkspaceSnapshotting: Sendable {
    func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot

    func removeSnapshot(_ snapshot: IsolatedWorkspaceSnapshot) async throws(SandboxExecutionError)

    func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?)
}

package extension WorkspaceSnapshotting {
    func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?) {
        (false, nil)
    }
}

// MARK: - Сканирование изменений, диффы и откат файлов

/// Типизированное диагностическое предупреждение безопасности при сканировании рабочей области.
package enum WorkspaceChangeSecurityWarning: Sendable, Equatable, Hashable {
    case protectedPathModified(relativePath: String)
    case symlinkEscapeBlocked(path: String)
}

/// Результат безопасного сканирования изменений рабочей области сессии.
package struct WorkspaceChangesScanResult: Sendable, Equatable {
    package let changedFiles: [AgentChangedFileItem]
    package let unpushedCommits: [AgentUnpushedCommitItem]
    package let detectedBranchName: String?
    package let availableBranches: [String]
    package let isGitRepository: Bool
    // periphery:ignore
    package let securityWarnings: [WorkspaceChangeSecurityWarning]

    package init(
        changedFiles: [AgentChangedFileItem] = [],
        unpushedCommits: [AgentUnpushedCommitItem] = [],
        detectedBranchName: String? = nil,
        availableBranches: [String] = [],
        isGitRepository: Bool = false,
        securityWarnings: [WorkspaceChangeSecurityWarning] = []
    ) {
        self.changedFiles = changedFiles
        self.unpushedCommits = unpushedCommits
        self.detectedBranchName = detectedBranchName
        self.availableBranches = availableBranches
        self.isGitRepository = isGitRepository
        self.securityWarnings = securityWarnings
    }
}

/// Контракт безопасного сканера изменённых файлов рабочей области.
package protocol WorkspaceChangesScanning: Sendable {
    // periphery:ignore
    func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult
}

/// Контракт построения документов диффа для просмотрщика изменений.
package protocol WorkspaceFileDiffProviding: Sendable {
    // periphery:ignore
    func buildDiffDocument(
        for fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> AgentFileDiffDocument

    // periphery:ignore
    func buildDiffDocuments(
        for files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> [AgentFileDiffDocument]
}

/// Контракт безопасного отката изменений в рабочей области.
package protocol WorkspaceChangesReverting: Sendable {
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

/// Контракт обнаружения и парсинга глобального и локального харнеса.
package protocol WorkspaceHarnessScanning: Sendable {
    func scanHarness(
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL
    ) -> HarnessCatalogSnapshot
}

// MARK: - Карантинное хранилище артефактов сессии

/// Результат пакетного прикрепления или сканирования артефактов сессии.
package struct SessionArtifactIngestResult: Sendable, Equatable {
    package let acceptedArtifacts: [AgentArtifactItem]
    // periphery:ignore
    package let securityWarnings: [AgentArtifactSecurityWarning]

    package init(
        acceptedArtifacts: [AgentArtifactItem] = [],
        securityWarnings: [AgentArtifactSecurityWarning] = []
    ) {
        self.acceptedArtifacts = acceptedArtifacts
        self.securityWarnings = securityWarnings
    }
}

/// Контракт карантинного хранения и обнаружения артефактов сессии.
package protocol SessionArtifactStoring: Sendable {
    func ingestExternalFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult

    func storeGeneratedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        data: Data,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) throws -> AgentArtifactItem

    func extractAndStoreResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> [AgentArtifactItem]

    @discardableResult
    func removeArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        sessionID: UUID
    ) -> Bool

    // periphery:ignore
    func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult

    // periphery:ignore
    func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String

    func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment]
}

// MARK: - Песочница исполнения процессов

/// Контракт изолированного запуска дочерних процессов в песочнице.
package protocol SandboxExecuting: Sendable {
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

package extension SandboxExecuting {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(command: command, authority: authority)
    }
}

// MARK: - Диспетчер хуков жизненного цикла

/// Контракт выполнения цепочки активных хуков жизненного цикла агента.
package protocol AgentHookDispatching: Sendable {
    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision]
}

// MARK: - JSONL хранилище событий сессий

/// Контракт персистентной записи и чтения журнала событий сессии.
package protocol SessionEventStoring: Sendable {
    func saveManifest(_ manifest: AgentSessionManifest) async throws

    func loadManifest(sessionID: UUID) async throws -> AgentSessionManifest?

    func loadAllManifests() async throws -> [AgentSessionManifest]

    func deleteSession(sessionID: UUID) async throws

    func appendEvent(_ event: AgentSessionEvent) async throws

    func upsertEvent(_ event: AgentSessionEvent) async throws

    func loadEvents(sessionID: UUID, actorTag: AgentActorTag) async throws -> [AgentSessionEvent]

    func offloadBlobIfNeeded(text: String, sessionID: UUID) async throws -> SessionBlobReference?

    func loadBlobText(reference: SessionBlobReference, sessionID: UUID) async throws -> String?

    @discardableResult
    func truncateEventsFrom(
        eventID: UUID,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> [AgentSessionEvent]

    func sessionDirectoryURL(for sessionID: UUID) -> URL
}

// MARK: - Индексация персональной базы знаний

/// Точка расширения для фоновой индексации событий в персональную базу знаний.
package struct KnowledgeBaseIndexingSink: Sendable {
    // periphery:ignore
    package let id: String
    package let onEvent: @Sendable (AgentSessionEvent) async -> Void

    // periphery:ignore
    package init(
        id: String,
        onEvent: @escaping @Sendable (AgentSessionEvent) async -> Void
    ) {
        self.id = id
        self.onEvent = onEvent
    }
}

// MARK: - Каталоги моделей, манифестов и Keychain

/// Контракт персистентного хранения конфигурации каталога манифестов агентов.
package protocol AgentCatalogStoring: Sendable {
    // periphery:ignore
    func loadCatalogConfiguration() throws -> AgentCatalogConfiguration
    // periphery:ignore
    func saveCatalogConfiguration(_ configuration: AgentCatalogConfiguration) throws
}

/// Контракт персистентного хранения каталога моделей LLM.
package protocol LLMModelCatalogStoring: Sendable {
    // periphery:ignore
    func loadCatalogConfiguration() throws -> LLMModelCatalogConfiguration
    // periphery:ignore
    func saveCatalogConfiguration(_ configuration: LLMModelCatalogConfiguration) throws
}

/// Контракт безопасного хранения API-ключей в Keychain.
package protocol LLMKeychainStoring: Sendable {
    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws
    func loadAPIKey(forModelID modelID: UUID) throws -> String?
    func deleteAPIKey(forModelID modelID: UUID) throws
}

/// Контракт клиента потокового вывода ответов LLM.
package protocol LLMStreamingClientProtocol: Sendable {
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error>
    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error>
}

package extension LLMStreamingClientProtocol {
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

/// Контракт негенеративного клиента System One Decisions API.
package protocol LLMDecisionsClientProtocol: Sendable {
    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse
}

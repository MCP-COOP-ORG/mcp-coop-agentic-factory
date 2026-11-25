// ABOUTME: Domain/Contracts/RuntimeStorageContracts.swift
// ROLE: Контракты персистентного хранения конфигураций проектов, событий сессий, артефактов и индексации базы знаний.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Выделенная группа контрактов хранилища из RuntimeContracts (ISP).

package import Foundation

/// Контракт персистентного хранения конфигураций проектов.
package protocol ProjectConfigStoring: Sendable {
    func saveProjectConfig(_ config: ProjectResourceConfig) throws
    func loadProjectConfig(id: UUID) throws -> ProjectResourceConfig?
    func loadAllProjectConfigs() throws -> [ProjectResourceConfig]
    func deleteProjectConfig(id: UUID) throws
    func findProjectConfig(matchingRootPath canonicalPath: String) throws -> ProjectResourceConfig?
}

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

/// Результат пакетного прикрепления или сканирования артефактов сессии.
package struct SessionArtifactIngestResult: Sendable, Equatable {
    package let acceptedArtifacts: [AgentArtifactItem]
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

    func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult

    func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String

    func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment]
}

/// Точка расширения для фоновой индексации событий в персональную базу знаний.
package struct KnowledgeBaseIndexingSink: Sendable {
    package let id: String
    package let onEvent: @Sendable (AgentSessionEvent) async -> Void

    package init(
        id: String,
        onEvent: @escaping @Sendable (AgentSessionEvent) async -> Void
    ) {
        self.id = id
        self.onEvent = onEvent
    }
}

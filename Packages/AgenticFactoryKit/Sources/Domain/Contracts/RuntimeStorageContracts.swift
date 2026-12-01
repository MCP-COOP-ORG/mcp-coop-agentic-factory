// ABOUTME: Domain/Contracts/RuntimeStorageContracts.swift
// ROLE: Контракт карантинного хранения артефактов сессии и точка расширения фоновой индексации базы знаний.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Контракты изоляции артефактов сессии и фоновой индексации событий для базы знаний.

package import Foundation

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
    /// Корневая директория сессий, внутри которой изолируются карантинные артефакты и staging-каталоги.
    var sessionsRootURL: URL { get }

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

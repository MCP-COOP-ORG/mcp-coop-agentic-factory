// ABOUTME: PresentationState/ProjectsStore+Ports.swift
// ROLE: Снимок каталога проектов ProjectsCatalogSnapshot и Struct Witness порт действий ProjectsActionPort.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; содержит только Sendable DTO и функциональные замыкания.
// CONTEXT: Изолирует ProjectsStore от файловой системы и персистентного хранения через структурированный порт действий.

package import Domain
package import Foundation

private enum ProjectsPortTokens {
    static let defaultScratchTitlePrefix = "Scratch "
    static let defaultProjectSessionTitlePrefix = "Session "
    static let defaultCustomProjectName = "Selected Project"
    static let defaultCustomProjectPath = "/Users/preview/Projects/selected-project"
    static let shortSessionIDPrefixLength = 6
}

/// Консистентный срез зарегистрированных проектов и всех манифестов сессий.
package struct ProjectsCatalogSnapshot: Equatable {
    package var projects: [ProjectResourceConfig]
    package var sessions: [AgentSessionManifest]

    package init(
        projects: [ProjectResourceConfig] = [],
        sessions: [AgentSessionManifest] = []
    ) {
        self.projects = projects
        self.sessions = sessions
    }

    package static let empty = ProjectsCatalogSnapshot()

    package static let previewSample = ProjectsCatalogSnapshot(
        projects: PresentationPreviewSeeds.sampleProjects,
        sessions: PresentationPreviewSeeds.sampleSessions
    )
}

/// Порт управления каталогом проектов и сессий (`Struct Witness`).
package struct ProjectsActionPort {
    package var loadCatalog: @MainActor () async throws -> ProjectsCatalogSnapshot
    package var pickAndAddProject: @MainActor () async throws -> ProjectResourceConfig?
    package var addProjectAtURL: @MainActor (URL) async throws -> ProjectResourceConfig
    package var removeProject: @MainActor (UUID) async throws -> Void
    package var setProjectTrusted: @MainActor (_ projectID: UUID, _ isTrusted: Bool) async throws
        -> ProjectResourceConfig
    package var setProjectMaxDelegationDepth: @MainActor (_ projectID: UUID, _ maxDelegationDepth: Int) async throws
        -> ProjectResourceConfig
    package var setProjectAmbientRoutinePolicy: @MainActor (_ projectID: UUID, _ policy: AmbientRoutinePolicy)
        async throws -> ProjectResourceConfig
    package var createProjectSession: @MainActor (_ projectID: UUID) async throws -> AgentSessionManifest
    package var createScratchSession: @MainActor () async throws -> AgentSessionManifest
    package var renameSession: @MainActor (_ sessionID: UUID, _ newTitle: String) async throws -> AgentSessionManifest
    package var setSessionPinned: @MainActor (_ sessionID: UUID, _ isPinned: Bool) async throws -> AgentSessionManifest
    package var setSessionArchived: @MainActor (_ sessionID: UUID, _ isArchived: Bool) async throws
        -> AgentSessionManifest
    package var markSessionRead: @MainActor (_ sessionID: UUID, _ isUnread: Bool) async throws -> AgentSessionManifest
    package var deleteSession: @MainActor (_ sessionID: UUID) async throws -> Void
    package var isSessionEmpty: @MainActor (_ sessionID: UUID) async -> Bool
    package var promoteScratchToProject: @MainActor (_ sessionID: UUID, _ projectID: UUID) async throws
        -> AgentSessionManifest
    package var revealProjectInFinder: @MainActor (_ rootDirectoryPath: String) -> Void
    package var copyToPasteboard: @MainActor (_ text: String) -> Void
    package var addProjectAllowedDomain: @MainActor (_ projectID: UUID, _ domain: String) async throws
        -> ProjectResourceConfig
    package var removeProjectAllowedDomain: @MainActor (_ projectID: UUID, _ domain: String) async throws
        -> ProjectResourceConfig

    package init(
        loadCatalog: @escaping @MainActor () async throws -> ProjectsCatalogSnapshot = { .empty },
        pickAndAddProject: @escaping @MainActor () async throws -> ProjectResourceConfig? = { nil },
        addProjectAtURL: @escaping @MainActor (URL) async throws
            -> ProjectResourceConfig = { ProjectResourceConfig(rootDirectoryURL: $0) },
        removeProject: @escaping @MainActor (UUID) async throws -> Void = { _ in },
        setProjectTrusted: @escaping @MainActor (_ projectID: UUID, _ isTrusted: Bool) async throws
            -> ProjectResourceConfig = {
                Self.makeStubProject(id: $0, isTrusted: $1)
            },
        setProjectMaxDelegationDepth: @escaping @MainActor (_ projectID: UUID, _ maxDelegationDepth: Int) async throws
            -> ProjectResourceConfig = {
                Self.makeStubProject(id: $0, maxDelegationDepth: $1)
            },
        setProjectAmbientRoutinePolicy: @escaping @MainActor (_ projectID: UUID, _ policy: AmbientRoutinePolicy)
        async throws -> ProjectResourceConfig = {
            Self.makeStubProject(id: $0, ambientRoutinePolicy: $1)
        },
        createProjectSession: @escaping @MainActor (_ projectID: UUID) async throws -> AgentSessionManifest = {
            Self.makeStubProjectSession(sessionID: UUID(), projectID: $0)
        },
        createScratchSession: @escaping @MainActor () async throws -> AgentSessionManifest = {
            Self.makeStubScratchSession(sessionID: UUID())
        },
        renameSession: @escaping @MainActor (_ sessionID: UUID, _ newTitle: String) async throws
            -> AgentSessionManifest = {
                Self.makeStubScratchSession(sessionID: $0, title: $1, isCustomTitle: true)
            },
        setSessionPinned: @escaping @MainActor (_ sessionID: UUID, _ isPinned: Bool) async throws
            -> AgentSessionManifest = {
                Self.makeStubScratchSession(sessionID: $0, isPinned: $1)
            },
        setSessionArchived: @escaping @MainActor (_ sessionID: UUID, _ isArchived: Bool) async throws
            -> AgentSessionManifest = {
                Self.makeStubScratchSession(sessionID: $0, isArchived: $1)
            },
        markSessionRead: @escaping @MainActor (_ sessionID: UUID, _ isUnread: Bool) async throws
            -> AgentSessionManifest = {
                Self.makeStubScratchSession(sessionID: $0, isUnread: $1)
            },
        deleteSession: @escaping @MainActor (_ sessionID: UUID) async throws -> Void = { _ in },
        isSessionEmpty: @escaping @MainActor (_ sessionID: UUID) async -> Bool = { _ in false },
        promoteScratchToProject: @escaping @MainActor (_ sessionID: UUID, _ projectID: UUID) async throws
            -> AgentSessionManifest = {
                Self.makeStubProjectSession(sessionID: $0, projectID: $1)
            },
        revealProjectInFinder: @escaping @MainActor (_ rootDirectoryPath: String) -> Void = { _ in },
        copyToPasteboard: @escaping @MainActor (_ text: String) -> Void = { _ in },
        addProjectAllowedDomain: @escaping @MainActor (_ projectID: UUID, _ domain: String) async throws
            -> ProjectResourceConfig = {
                Self.makeStubProject(id: $0, allowedNetworkDomains: [$1])
            },
        removeProjectAllowedDomain: @escaping @MainActor (_ projectID: UUID, _ domain: String) async throws
            -> ProjectResourceConfig = { projectID, _ in
                Self.makeStubProject(id: projectID)
            }
    ) {
        self.loadCatalog = loadCatalog
        self.pickAndAddProject = pickAndAddProject
        self.addProjectAtURL = addProjectAtURL
        self.removeProject = removeProject
        self.setProjectTrusted = setProjectTrusted
        self.setProjectMaxDelegationDepth = setProjectMaxDelegationDepth
        self.setProjectAmbientRoutinePolicy = setProjectAmbientRoutinePolicy
        self.createProjectSession = createProjectSession
        self.createScratchSession = createScratchSession
        self.renameSession = renameSession
        self.setSessionPinned = setSessionPinned
        self.setSessionArchived = setSessionArchived
        self.markSessionRead = markSessionRead
        self.deleteSession = deleteSession
        self.isSessionEmpty = isSessionEmpty
        self.promoteScratchToProject = promoteScratchToProject
        self.revealProjectInFinder = revealProjectInFinder
        self.copyToPasteboard = copyToPasteboard
        self.addProjectAllowedDomain = addProjectAllowedDomain
        self.removeProjectAllowedDomain = removeProjectAllowedDomain
    }

    private static func makeStubProject(
        id: UUID,
        isTrusted: Bool = false,
        maxDelegationDepth: Int = AgentToolTokens.defaultMaxDelegationDepth,
        ambientRoutinePolicy: AmbientRoutinePolicy = .disabled,
        allowedNetworkDomains: [String] = []
    ) -> ProjectResourceConfig {
        ProjectResourceConfig(
            id: id,
            name: ProjectsPortTokens.defaultCustomProjectName,
            rootDirectoryURL: URL(fileURLWithPath: ProjectsPortTokens.defaultCustomProjectPath, isDirectory: true),
            isTrusted: isTrusted,
            allowedNetworkDomains: allowedNetworkDomains,
            maxDelegationDepth: maxDelegationDepth,
            ambientRoutinePolicy: ambientRoutinePolicy
        )
    }

    private static func makeStubScratchSession(
        sessionID: UUID,
        title: String? = nil,
        isPinned: Bool = false,
        isArchived: Bool = false,
        isUnread: Bool = false,
        isCustomTitle: Bool = false
    ) -> AgentSessionManifest {
        AgentSessionManifest(
            sessionID: sessionID,
            title: title ?? (
                ProjectsPortTokens.defaultScratchTitlePrefix
                    + String(sessionID.uuidString.prefix(ProjectsPortTokens.shortSessionIDPrefixLength))
            ),
            authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: sessionID),
            isPinned: isPinned,
            isArchived: isArchived,
            isUnread: isUnread,
            isCustomTitle: isCustomTitle
        )
    }

    private static func makeStubProjectSession(sessionID: UUID, projectID: UUID) -> AgentSessionManifest {
        let project = makeStubProject(id: projectID)
        return AgentSessionManifest(
            sessionID: sessionID,
            title: ProjectsPortTokens.defaultProjectSessionTitlePrefix
                + String(sessionID.uuidString.prefix(ProjectsPortTokens.shortSessionIDPrefixLength)),
            authority: PresentationPreviewSeeds.makeProjectAuthority(sessionID: sessionID, project: project),
            projectID: projectID
        )
    }

    package static let noop = ProjectsActionPort()

    package static let previewMock = ProjectsActionPort(
        loadCatalog: { .previewSample }
    )
}

package extension ProjectsStore {
    func setProjectAmbientRoutinePolicy(id: UUID, policy: AmbientRoutinePolicy) async {
        let normalized = AmbientRoutinePolicy(
            isEnabled: policy.isEnabled,
            cooldownSeconds: policy.cooldownSeconds
        )
        let previousProjects = projects
        if let index = projects.firstIndex(where: { $0.id == id }) {
            projects[index].ambientRoutinePolicy = normalized
        }
        lastErrorMessage = nil
        do {
            let updated = try await port.setProjectAmbientRoutinePolicy(id, normalized)
            upsertProject(updated)
        } catch {
            projects = previousProjects
            lastErrorMessage = formatError(error)
        }
    }
}

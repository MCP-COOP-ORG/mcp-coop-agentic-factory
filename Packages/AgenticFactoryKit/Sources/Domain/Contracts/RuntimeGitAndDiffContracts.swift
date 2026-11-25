// ABOUTME: Domain/Contracts/RuntimeGitAndDiffContracts.swift
// ROLE: Контракты Scratch-сессий, границ рабочей области, изолированных снапшотов, Git-сканера, диффов и отката.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Выделенная группа контрактов рабочей области и Git/диффов из RuntimeContracts (ISP).

package import Foundation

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

/// Контракт канонизации путей и защиты границ рабочей области.
package protocol WorkspaceBoundaryValidating: Sendable {
    func validatePath(
        _ candidateURL: URL,
        intent: WorkspaceAccessIntent,
        authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> URL
}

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
    package let sourceProjectRootPath: String?

    package var snapshotDirectoryURL: URL {
        URL(fileURLWithPath: snapshotDirectoryPath, isDirectory: true)
    }

    package var sourceProjectRootURL: URL? {
        sourceProjectRootPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    package init(
        sessionID: UUID,
        actorTag: AgentActorTag,
        snapshotDirectoryURL: URL,
        mechanism: Mechanism,
        sourceProjectRootURL: URL? = nil
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.snapshotDirectoryPath = snapshotDirectoryURL.path
        self.mechanism = mechanism
        self.sourceProjectRootPath = sourceProjectRootURL?.path
    }
}

/// Контракт создания и очистки изолированных рабочих копий для параллельных агентов.
package protocol WorkspaceSnapshotting: Sendable {
    var configuredWorktreesRootURL: URL? { get }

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
    var configuredWorktreesRootURL: URL? {
        nil
    }

    func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?) {
        (false, nil)
    }
}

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
    func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult
}

/// Контракт построения документов диффа для просмотрщика изменений.
package protocol WorkspaceFileDiffProviding: Sendable {
    func buildDiffDocument(
        for fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> AgentFileDiffDocument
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

// ABOUTME: Domain/Contracts/RuntimeGitAndDiffContracts.swift
// ROLE: Модели изолированных снапшотов, результатов сканирования Git и контракт безопасного отката изменений.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Предоставляет контракты и структуры данных для отслеживания изменений рабочей области и отката Git-дельта.

package import Foundation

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

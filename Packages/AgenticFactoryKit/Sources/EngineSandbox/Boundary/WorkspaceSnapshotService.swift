// ABOUTME: EngineSandbox/Boundary/WorkspaceSnapshotService.swift
// ROLE: Создание и удаление изолированных снапшотов рабочих областей через detached git worktree или APFS Copy-on-Write (Darwin.clonefile).
// BOUNDARIES: Запрещены модификация исходных файлов проекта, сетевые вызовы и платформенные UI-фреймворки.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation
import Darwin

/// Константы системных вызовов клонирования снапшотов рабочей области.
enum WorkspaceSnapshotTokens: Sendable {
    static let clonefileNoFlags: UInt32 = 0
}

/// Сервис файловой изоляции сессий и параллельных субагентов (`[SA-1..3]`).
/// Для Git-репозиториев создаёт легковесный `git worktree --detach` через `SafeGitCommandRunner`,
/// а для обычных папок использует мгновенный APFS Copy-on-Write клон через системный вызов `Darwin.clonefile`.
package struct WorkspaceSnapshotService: WorkspaceSnapshotting, Sendable {
    /// Корневая директория для размещения изолированных рабочих копий (`~/.mcp-coop/sandbox/worktrees`).
    package let worktreesRootURL: URL
    private let gitRunner: SafeGitCommandRunner

    package init(
        worktreesRootURL: URL? = nil,
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner()
    ) {
        self.worktreesRootURL = worktreesRootURL ?? SandboxTokens.worktreesRootURL()
        self.gitRunner = gitRunner
    }

    /// Определяет, является ли папка проекта Git-репозиторием, и возвращает имя текущей активной ветки.
    package func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?) {
        let canonicalProjectURL = projectRootURL.resolvingSymlinksInPath().standardizedFileURL
        let isGit = gitRunner.isGitRepository(at: canonicalProjectURL)
        guard isGit else {
            return (false, nil)
        }
        return (true, gitRunner.detectCurrentBranch(in: canonicalProjectURL))
    }

    /// Создаёт изолированный снапшот рабочей области для указанного `actorTag` от базового корня проекта.
    // swiftlint:disable async_without_await
    package func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot {
        // swiftlint:enable async_without_await
        guard authority.capabilities.contains(.createWorktree) else {
            throw .capabilityDenied(required: .createWorktree)
        }

        let fileManager = FileManager.default
        let sourceRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let snapshotFolderName = "\(authority.sessionID.uuidString)\(SandboxTokens.snapshotNameSeparator)\(actorTag.code)"
        let snapshotURL = worktreesRootURL.appendingPathComponent(snapshotFolderName, isDirectory: true)

        do {
            try fileManager.createDirectory(at: worktreesRootURL, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: snapshotURL.path) {
                try fileManager.removeItem(at: snapshotURL)
            }
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }

        if gitRunner.isGitRepository(at: sourceRootURL),
           createDetachedGitWorktree(sourceRootURL: sourceRootURL, destinationURL: snapshotURL) {
            return IsolatedWorkspaceSnapshot(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                snapshotDirectoryURL: snapshotURL.resolvingSymlinksInPath().standardizedFileURL,
                mechanism: .gitWorktree
            )
        }

        try? fileManager.removeItem(at: snapshotURL)
        try createAPFSCopyOnWriteClone(
            sourceRootURL: sourceRootURL,
            destinationURL: snapshotURL,
            using: fileManager
        )

        return IsolatedWorkspaceSnapshot(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            snapshotDirectoryURL: snapshotURL.resolvingSymlinksInPath().standardizedFileURL,
            mechanism: .apfsCopyOnWrite
        )
    }

    /// Удаляет изолированный снапшот с диска по завершении его задачи.
    // swiftlint:disable:next async_without_await
    package func removeSnapshot(_ snapshot: IsolatedWorkspaceSnapshot) async throws(SandboxExecutionError) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: snapshot.snapshotDirectoryURL.path) else {
            return
        }
        do {
            try fileManager.removeItem(at: snapshot.snapshotDirectoryURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    // MARK: - Приватные помощники создания git worktree и APFS CoW клона

    private func createDetachedGitWorktree(sourceRootURL: URL, destinationURL: URL) -> Bool {
        _ = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandWorktree,
                SandboxTokens.gitWorktreeActionPrune
            ],
            in: sourceRootURL
        )
        let output = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandWorktree,
                SandboxTokens.gitWorktreeActionAdd,
                SandboxTokens.gitWorktreeFlagDetach,
                destinationURL.path
            ],
            in: sourceRootURL
        )
        return output.isSuccess && FileManager.default.fileExists(atPath: destinationURL.path)
    }

    private func createAPFSCopyOnWriteClone(
        sourceRootURL: URL,
        destinationURL: URL,
        using fileManager: FileManager
    ) throws(SandboxExecutionError) {
        // Пути C-строк передаются синхронно на время вызова Darwin.clonefile без удержания указателей.
        let cloneResult = unsafe Darwin.clonefile(
            sourceRootURL.path,
            destinationURL.path,
            WorkspaceSnapshotTokens.clonefileNoFlags
        )
        if cloneResult == 0 {
            return
        }
        do {
            try fileManager.copyItem(at: sourceRootURL, to: destinationURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }
}

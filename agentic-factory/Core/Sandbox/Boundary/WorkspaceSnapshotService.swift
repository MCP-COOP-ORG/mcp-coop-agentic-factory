//
//  WorkspaceSnapshotService.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Сервис создания и очистки изолированных файловых снапшотов для сессий и параллельных саб-агентов через git worktree или APFS Copy-on-Write clonefile (AC-3, AC-4 / Subagent & Session Isolation / Sendable / DRY)
//

import Darwin
import Foundation

/// Сервис файловой изоляции сессий (`Work in a New Worktree`) и параллельных саб-агентов (`[SA-1..3]` — `AC-3`, `AC-4`).
/// Для Git-репозиториев создаёт легковесный `git worktree --detach` через `SafeGitCommandRunner`, а для обычных папок
/// использует мгновенный APFS Copy-on-Write клон через системный вызов `Darwin.clonefile`.
nonisolated public struct WorkspaceSnapshotService: WorkspaceSnapshotting, Sendable {
    private static let clonefileNoFlags: UInt32 = 0

    /// Корневая директория для размещения изолированных рабочих копий (`~/.mcp-coop/sandbox/worktrees`).
    public let worktreesRootURL: URL
    private let gitRunner: SafeGitCommandRunner

    public init(
        worktreesRootURL: URL? = nil,
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner()
    ) {
        self.worktreesRootURL = worktreesRootURL ?? SandboxTokens.worktreesRootURL()
        self.gitRunner = gitRunner
    }

    /// Определяет, является ли папка проекта Git-репозиторием, и возвращает имя текущей ветки (`main` и т.д. — `AC-2`, `AC-3`).
    public func detectCheckoutMetadata(
        for projectRootURL: URL
    ) -> (isGitRepository: Bool, branchName: String?) {
        let canonicalProjectURL = projectRootURL.resolvingSymlinksInPath().standardizedFileURL
        let isGit = gitRunner.isGitRepository(at: canonicalProjectURL)
        guard isGit else {
            return (false, nil)
        }
        return (true, gitRunner.detectCurrentBranch(in: canonicalProjectURL))
    }

    /// Создаёт изолированный снапшот рабочей области для указанного `actorTag` от базового корня проекта (`AC-3`, `AC-4`).
    public func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot {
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

    /// Удаляет изолированный снапшот с диска по завершении его задачи (`AC-3`, `AC-4`).
    public func removeSnapshot(_ snapshot: IsolatedWorkspaceSnapshot) async throws(SandboxExecutionError) {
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

    // MARK: - Private Helpers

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
        let cloneResult = Darwin.clonefile(
            sourceRootURL.path,
            destinationURL.path,
            Self.clonefileNoFlags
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

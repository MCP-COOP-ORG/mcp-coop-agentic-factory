//
//  WorkspaceSnapshotService.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Сервис создания и очистки изолированных файловых снапшотов для параллельных саб-агентов через git worktree или APFS Copy-on-Write clonefile (AC-4 / Subagent Isolation / Sendable)
//

import Darwin
import Foundation

/// Сервис файловой изоляции параллельных саб-агентов (`[SA-1..3]` — `AC-4`).
/// Для Git-репозиториев создаёт легковесный `git worktree --detach`, а для обычных папок
/// использует мгновенный APFS Copy-on-Write клон через системный вызов `Darwin.clonefile`.
nonisolated public struct WorkspaceSnapshotService: WorkspaceSnapshotting, Sendable {
    private static let gitDirectoryName = ".git"
    private static let snapshotNameSeparator = "-"
    private static let gitFlagRepositoryPath = "-C"
    private static let gitSubcommandWorktree = "worktree"
    private static let gitWorktreeActionAdd = "add"
    private static let gitWorktreeFlagDetach = "--detach"
    private static let clonefileNoFlags: UInt32 = 0

    /// Корневая директория для размещения изолированных рабочих копий саб-агентов (`~/.mcp-coop/sandbox/worktrees`).
    public let worktreesRootURL: URL

    public init(worktreesRootURL: URL? = nil) {
        self.worktreesRootURL = worktreesRootURL ?? SandboxTokens.worktreesRootURL()
    }

    /// Создаёт изолированный снапшот рабочей области для указанного `actorTag` (`AC-4`).
    public func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot {
        guard authority.capabilities.contains(.createWorktree) else {
            throw .capabilityDenied(required: .createWorktree)
        }

        let fileManager = FileManager.default
        let sourceRootURL = authority.rootDirectoryURL
        let snapshotFolderName = "\(authority.sessionID.uuidString)\(Self.snapshotNameSeparator)\(actorTag.code)"
        let snapshotURL = worktreesRootURL.appendingPathComponent(snapshotFolderName, isDirectory: true)

        do {
            try fileManager.createDirectory(at: worktreesRootURL, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: snapshotURL.path) {
                try fileManager.removeItem(at: snapshotURL)
            }
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }

        let gitMetadataURL = sourceRootURL.appendingPathComponent(Self.gitDirectoryName)
        if fileManager.fileExists(atPath: gitMetadataURL.path),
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

    /// Удаляет изолированный снапшот саб-агента с диска по завершении его задачи (`AC-4`).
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
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return false
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.gitBinaryPath)
        process.arguments = [
            Self.gitFlagRepositoryPath,
            sourceRootURL.path,
            Self.gitSubcommandWorktree,
            Self.gitWorktreeActionAdd,
            Self.gitWorktreeFlagDetach,
            destinationURL.path
        ]
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
                && FileManager.default.fileExists(atPath: destinationURL.path)
        } catch {
            return false
        }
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

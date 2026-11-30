// ABOUTME: EngineSandbox/Boundary/WorkspaceSnapshotService.swift
// ROLE: Создание и удаление изолированных снапшотов рабочих областей через detached git worktree или APFS Copy-on-Write (Darwin.clonefile).
// BOUNDARIES: nonisolated, SE-0458; запрещены модификация исходных файлов проекта, сетевые вызовы и платформенные UI-фреймворки.
// CONTEXT: Изолирует рабочие копии агентов поверх SafeGitCommandRunner и Darwin.clonefile для параллельного исполнения в EngineRuntime.

package import Domain
package import Foundation
import Darwin

/// Константы системных вызовов клонирования снапшотов рабочей области.
enum WorkspaceSnapshotTokens: Sendable {
    static let clonefileNoFlags: UInt32 = 0
}

/// Акторная очередь сериализации операций `git worktree add/remove` по `projectRootPath` для исключения гонок на
/// `.git/config.lock`.
private actor GitWorktreeCoordinator {
    private var activeProjectPaths: Set<String> = []
    private var waitersByProjectPath: [String: [CheckedContinuation<Void, Never>]] = [:]

    func withProjectLock<T: Sendable>(
        projectRootPath: String,
        operation: @Sendable () async throws(SandboxExecutionError) -> T
    ) async throws(SandboxExecutionError) -> T {
        if activeProjectPaths.contains(projectRootPath) {
            await withCheckedContinuation { continuation in
                waitersByProjectPath[projectRootPath, default: []].append(continuation)
            }
        } else {
            activeProjectPaths.insert(projectRootPath)
        }
        defer { releaseLock(for: projectRootPath) }
        return try await operation()
    }

    private func releaseLock(for projectRootPath: String) {
        if var waiters = waitersByProjectPath[projectRootPath], !waiters.isEmpty {
            let next = waiters.removeFirst()
            if waiters.isEmpty {
                waitersByProjectPath.removeValue(forKey: projectRootPath)
            } else {
                waitersByProjectPath[projectRootPath] = waiters
            }
            next.resume()
        } else {
            activeProjectPaths.remove(projectRootPath)
        }
    }
}

/// Сервис файловой изоляции сессий и параллельных субагентов (`[SA-1..3]`).
/// Для Git-репозиториев создаёт легковесный `git worktree --detach` через `SafeGitCommandRunner`,
/// а для обычных папок использует мгновенный APFS Copy-on-Write клон через системный вызов `Darwin.clonefile`.
package struct WorkspaceSnapshotService: Sendable {
    /// Корневая директория для размещения изолированных рабочих копий (`~/.mcp-coop/sandbox/worktrees`).
    package let worktreesRootURL: URL
    package var configuredWorktreesRootURL: URL? {
        worktreesRootURL
    }

    private let gitRunner: SafeGitCommandRunner
    private let worktreeCoordinator = GitWorktreeCoordinator()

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
    package func createSnapshot(
        for actorTag: AgentActorTag,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot {
        guard authority.capabilities.contains(.createWorktree) else {
            throw .capabilityDenied(required: .createWorktree)
        }

        let sourceRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let snapshotFolderName = "\(authority.sessionID.uuidString)\(SandboxTokens.snapshotNameSeparator)\(actorTag.code)"
        let snapshotURL = worktreesRootURL.appendingPathComponent(snapshotFolderName, isDirectory: true)
        let rootURL = worktreesRootURL
        let runner = gitRunner

        return try await worktreeCoordinator.withProjectLock(
            projectRootPath: sourceRootURL.path
        ) { () throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot in
            try Self.performCreateSnapshot(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                sourceRootURL: sourceRootURL,
                snapshotURL: snapshotURL,
                worktreesRootURL: rootURL,
                gitRunner: runner
            )
        }
    }

    /// Удаляет изолированный снапшот с диска по завершении его задачи (`git worktree remove --force` для Git).
    package func removeSnapshot(_ snapshot: IsolatedWorkspaceSnapshot) async throws(SandboxExecutionError) {
        let resolvedProjectRoot = Self.resolveProjectRootURL(for: snapshot)
        let lockKey = resolvedProjectRoot?.path ?? snapshot.snapshotDirectoryURL.path
        let runner = gitRunner

        try await worktreeCoordinator.withProjectLock(
            projectRootPath: lockKey
        ) { () throws(SandboxExecutionError) in
            try Self.performRemoveSnapshot(
                snapshot,
                projectRootURL: resolvedProjectRoot,
                gitRunner: runner
            )
        }
    }

    // MARK: - Приватные помощники создания git worktree и APFS CoW клона

    private static func performCreateSnapshot(
        sessionID: UUID,
        actorTag: AgentActorTag,
        sourceRootURL: URL,
        snapshotURL: URL,
        worktreesRootURL: URL,
        gitRunner: SafeGitCommandRunner
    ) throws(SandboxExecutionError) -> IsolatedWorkspaceSnapshot {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: worktreesRootURL, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: snapshotURL.path) {
                try fileManager.removeItem(at: snapshotURL)
            }
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }

        if gitRunner.isGitRepository(at: sourceRootURL),
           createDetachedGitWorktree(sourceRootURL: sourceRootURL, destinationURL: snapshotURL, gitRunner: gitRunner) {
            return IsolatedWorkspaceSnapshot(
                sessionID: sessionID,
                actorTag: actorTag,
                snapshotDirectoryURL: snapshotURL.resolvingSymlinksInPath().standardizedFileURL,
                mechanism: .gitWorktree,
                sourceProjectRootURL: sourceRootURL
            )
        }

        try? fileManager.removeItem(at: snapshotURL)
        try createAPFSCopyOnWriteClone(
            sourceRootURL: sourceRootURL,
            destinationURL: snapshotURL,
            using: fileManager
        )

        return IsolatedWorkspaceSnapshot(
            sessionID: sessionID,
            actorTag: actorTag,
            snapshotDirectoryURL: snapshotURL.resolvingSymlinksInPath().standardizedFileURL,
            mechanism: .apfsCopyOnWrite,
            sourceProjectRootURL: sourceRootURL
        )
    }

    private static func performRemoveSnapshot(
        _ snapshot: IsolatedWorkspaceSnapshot,
        projectRootURL: URL?,
        gitRunner: SafeGitCommandRunner
    ) throws(SandboxExecutionError) {
        let fileManager = FileManager.default
        let snapshotURL = snapshot.snapshotDirectoryURL
        let exists = fileManager.fileExists(atPath: snapshotURL.path)
        if snapshot.mechanism == .gitWorktree, let projectRootURL, gitRunner.isGitRepository(at: projectRootURL) {
            let removeOutput = gitRunner.runGit(
                subcommandArguments: [
                    SandboxTokens.gitSubcommandWorktree,
                    SandboxTokens.gitWorktreeActionRemove,
                    SandboxTokens.gitWorktreeFlagForce,
                    snapshotURL.path
                ],
                in: projectRootURL
            )
            if removeOutput.isSuccess, !fileManager.fileExists(atPath: snapshotURL.path) {
                return
            }
        }

        guard exists else {
            if snapshot.mechanism == .gitWorktree, let projectRootURL, gitRunner.isGitRepository(at: projectRootURL) {
                _ = gitRunner.runGit(
                    subcommandArguments: [SandboxTokens.gitSubcommandWorktree, SandboxTokens.gitWorktreeActionPrune],
                    in: projectRootURL
                )
            }
            return
        }

        do {
            try fileManager.removeItem(at: snapshotURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
        if snapshot.mechanism == .gitWorktree, let projectRootURL, gitRunner.isGitRepository(at: projectRootURL) {
            _ = gitRunner.runGit(
                subcommandArguments: [SandboxTokens.gitSubcommandWorktree, SandboxTokens.gitWorktreeActionPrune],
                in: projectRootURL
            )
        }
    }

    private static func resolveProjectRootURL(for snapshot: IsolatedWorkspaceSnapshot) -> URL? {
        if let explicit = snapshot.sourceProjectRootURL {
            return explicit.resolvingSymlinksInPath().standardizedFileURL
        }
        let dotGitFile = snapshot.snapshotDirectoryURL.appendingPathComponent(".git", isDirectory: false)
        guard let content = try? String(contentsOf: dotGitFile, encoding: .utf8) else {
            return nil
        }
        let prefix = "gitdir:"
        guard let line = content.split(separator: "\n").first(where: { $0.hasPrefix(prefix) }) else {
            return nil
        }
        let gitDirPath = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
        let gitDirURL = URL(fileURLWithPath: gitDirPath, isDirectory: true).standardizedFileURL
        let components = gitDirURL.pathComponents
        if let gitIndex = components.lastIndex(of: ".git"), gitIndex > 0 {
            let rootPath = NSString.path(withComponents: Array(components.prefix(gitIndex)))
            return URL(fileURLWithPath: rootPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        }
        return nil
    }

    private static func createDetachedGitWorktree(
        sourceRootURL: URL,
        destinationURL: URL,
        gitRunner: SafeGitCommandRunner
    ) -> Bool {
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

    private static func createAPFSCopyOnWriteClone(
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

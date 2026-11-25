// ABOUTME: EngineRuntime/Kernel/CheckoutUndoService.swift
// ROLE: Сервис резервного копирования чекпоинтов файлов, отката Undo и переключения режимов изоляции worktree/CoW.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, AppKit и AppStrings; работает только с Domain и EngineSandbox.
// CONTEXT: Выделен из AgentKernel+CheckoutAndUndo для соблюдения SRP и уменьшения размера расширения ядра.

import Domain
import EngineSandbox
import Foundation

/// Результат переключения режима изоляции рабочей области сессии.
struct IsolationModeTransitionOutcome: Sendable {
    let updatedAuthority: WorkspaceAuthority
    let createdSnapshot: IsolatedWorkspaceSnapshot?
    let fallbackSnapshotToRemove: IsolatedWorkspaceSnapshot?
    let shouldRemoveActiveSnapshot: Bool
}

/// Чистый неизолированный сервис чекпоинтов файлов, отката изменений и переключения режимов изоляции.
struct CheckoutUndoService: Sendable {
    typealias TurnFileBackupEntry = AgentKernel.TurnFileBackupEntry

    init() {}

    /// Переключает режим изоляции между `.directCheckout` и `.isolatedSnapshot` (`git worktree` / APFS CoW).
    func transitionIsolationMode(
        to mode: WorkspaceIsolationMode,
        currentAuthority: WorkspaceAuthority,
        hasActiveSnapshot: Bool,
        snapshotService: any WorkspaceSnapshotting
    ) async throws -> IsolationModeTransitionOutcome {
        let projectRootURL = currentAuthority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let metadata = snapshotService.detectCheckoutMetadata(for: projectRootURL)
        let resolvedBranch = metadata.branchName ?? currentAuthority.checkoutContext?.baseBranchName
        var updatedAuthority = currentAuthority

        switch mode {
        case .isolatedSnapshot:
            var baseProjectAuthority = currentAuthority
            baseProjectAuthority.rootDirectoryPath = projectRootURL.path
            let snapshot = try await snapshotService.createSnapshot(for: .mainAgent, authority: baseProjectAuthority)
            updatedAuthority.rootDirectoryPath = snapshot.snapshotDirectoryPath
            updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRootURL.path,
                baseBranchName: resolvedBranch,
                isGitRepository: metadata.isGitRepository,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: snapshot.snapshotDirectoryPath
            )
            return IsolationModeTransitionOutcome(
                updatedAuthority: updatedAuthority,
                createdSnapshot: snapshot,
                fallbackSnapshotToRemove: nil,
                shouldRemoveActiveSnapshot: false
            )

        case .directCheckout:
            var fallbackSnapshot: IsolatedWorkspaceSnapshot?
            if !hasActiveSnapshot,
               let isolatedPath = currentAuthority.checkoutContext?.isolatedDirectoryPath,
               !isolatedPath.isEmpty,
               isolatedPath != projectRootURL.path {
                fallbackSnapshot = IsolatedWorkspaceSnapshot(
                    sessionID: currentAuthority.sessionID,
                    actorTag: .mainAgent,
                    snapshotDirectoryURL: URL(fileURLWithPath: isolatedPath, isDirectory: true),
                    mechanism: metadata.isGitRepository ? .gitWorktree : .apfsCopyOnWrite,
                    sourceProjectRootURL: projectRootURL
                )
            }
            updatedAuthority.rootDirectoryPath = projectRootURL.path
            updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRootURL.path,
                baseBranchName: resolvedBranch,
                isGitRepository: metadata.isGitRepository,
                isolationMode: .directCheckout,
                isolatedDirectoryPath: nil
            )
            return IsolationModeTransitionOutcome(
                updatedAuthority: updatedAuthority,
                createdSnapshot: nil,
                fallbackSnapshotToRemove: fallbackSnapshot,
                shouldRemoveActiveSnapshot: hasActiveSnapshot
            )
        }
    }

    /// Фиксирует исходное состояние файла в память и на диск до его первой модификации в ходе.
    func captureFileCheckpoint(
        authority: WorkspaceAuthority,
        userEventID: UUID,
        normalizedPath: String,
        existingTurnEntries: [String: TurnFileBackupEntry],
        sessionDirectoryURL: URL
    ) -> TurnFileBackupEntry {
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let fileURL = rootURL.appendingPathComponent(normalizedPath).standardizedFileURL
        let exists = FileManager.default.fileExists(atPath: fileURL.path)
        let entry = TurnFileBackupEntry(
            relativePath: normalizedPath,
            existedBeforeTurn: exists,
            originalData: exists ? (try? Data(contentsOf: fileURL)) : nil
        )

        var updatedEntries = existingTurnEntries
        updatedEntries[normalizedPath] = entry

        let turnCheckpointsDir = sessionDirectoryURL
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)
            .appendingPathComponent(userEventID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: turnCheckpointsDir)
        let manifestURL = turnCheckpointsDir.appendingPathComponent(
            SandboxTokens.checkpointsManifestFileName,
            isDirectory: false
        )
        let data = try? JSONEncoder().encode(Array(updatedEntries.values))
        try? data?.write(to: manifestURL, options: .atomic)
        return entry
    }

    /// Восстанавливает файлы из самых ранних чекпоинтов откатываемых ходов и очищает каталоги бэкапов.
    func restoreFileCheckpoints(
        forTurnIDs turnIDs: [UUID],
        authority: WorkspaceAuthority,
        inMemoryByTurnID: [UUID: [String: TurnFileBackupEntry]],
        sessionDirectoryURL: URL
    ) {
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let checkpointsBaseDir = sessionDirectoryURL
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)

        let earliestByPath = collectEarliestCheckpoints(
            forTurnIDs: turnIDs,
            inMemoryByTurnID: inMemoryByTurnID,
            checkpointsBaseDir: checkpointsBaseDir
        )
        for (path, entry) in earliestByPath {
            let fileURL = rootURL.appendingPathComponent(path).standardizedFileURL
            if entry.existedBeforeTurn, let data = entry.originalData {
                try? FileManager.default.createDirectory(
                    at: fileURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try? data.write(to: fileURL, options: .atomic)
            } else if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }

        for turnID in turnIDs {
            try? FileManager.default.removeItem(at: checkpointsBaseDir.appendingPathComponent(
                turnID.uuidString,
                isDirectory: true
            ))
        }
    }

    /// Нормализует относительный путь файла относительно корня воркспейса без ведущих `./` и `/`.
    static func normalizeCheckpointRelativePath(_ rawPath: String, rootURL: URL?) -> String {
        var trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let rootURL, trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            let resolvedRootPath = rootURL.resolvingSymlinksInPath().standardizedFileURL.path
            let candidateURL = URL(fileURLWithPath: trimmed).resolvingSymlinksInPath().standardizedFileURL
            let rootPrefix = resolvedRootPath + SandboxTokens.pathSeparator
            if candidateURL.path.hasPrefix(rootPrefix) {
                trimmed = String(candidateURL.path.dropFirst(rootPrefix.count))
            }
        }
        while trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) || trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
            if trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.dotSlashPrefix.count))
            } else if trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.slashPrefix.count))
            }
        }
        return trimmed
    }

    private func collectEarliestCheckpoints(
        forTurnIDs turnIDs: [UUID],
        inMemoryByTurnID: [UUID: [String: TurnFileBackupEntry]],
        checkpointsBaseDir: URL
    ) -> [String: TurnFileBackupEntry] {
        var earliestByPath: [String: TurnFileBackupEntry] = [:]
        for turnID in turnIDs {
            let entries = loadCheckpointEntries(
                forTurnID: turnID,
                inMemoryByTurnID: inMemoryByTurnID,
                checkpointsBaseDir: checkpointsBaseDir
            )
            for (path, entry) in entries where earliestByPath[path] == nil {
                earliestByPath[path] = entry
            }
        }
        return earliestByPath
    }

    private func loadCheckpointEntries(
        forTurnID turnID: UUID,
        inMemoryByTurnID: [UUID: [String: TurnFileBackupEntry]],
        checkpointsBaseDir: URL
    ) -> [String: TurnFileBackupEntry] {
        if let inMemory = inMemoryByTurnID[turnID] {
            return inMemory
        }
        let manifestURL = checkpointsBaseDir
            .appendingPathComponent(turnID.uuidString, isDirectory: true)
            .appendingPathComponent(SandboxTokens.checkpointsManifestFileName, isDirectory: false)
        guard let data = try? Data(contentsOf: manifestURL),
              let diskEntries = try? JSONDecoder().decode([TurnFileBackupEntry].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: diskEntries.map { ($0.relativePath, $0) })
    }
}

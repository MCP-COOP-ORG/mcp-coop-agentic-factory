//
//  WorkspaceSnapshotServiceTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты файловой изоляции параллельных саб-агентов через APFS Copy-on-Write и реальные detached git worktree снапшоты (AC-4)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceSnapshotService SDD Tests (AC-4)")
struct WorkspaceSnapshotServiceTests {
    private static let testPrefix = "mcpcoop-snapshot-tests-"
    private static let sharedFileName = "SharedModel.swift"
    private static let originalContent = "struct SharedModel { let version = 1 }"
    private static let mutatedContent = "struct SharedModel { let version = 2 }"

    @Test("AC-4: Creates isolated APFS Copy-on-Write snapshot for non-Git directory where mutations do not affect parent")
    func subagentAPFSSnapshotIsolatesMutationsAndCleansUp() async throws {
        let rootWorkspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let worktreesRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: rootWorkspaceURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
        }

        let parentFileURL = rootWorkspaceURL.appendingPathComponent(Self.sharedFileName)
        try Data(Self.originalContent.utf8).write(to: parentFileURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootWorkspaceURL.path),
            rootDirectoryURL: rootWorkspaceURL,
            capabilities: .defaultProjectCapabilities
        )

        let service = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let targetSubagent = AgentActorTag.subAgent(index: SandboxTestSupport.firstSubagentIndex)
        let snapshot = try await service.createSnapshot(for: targetSubagent, authority: authority)

        #expect(snapshot.actorTag == targetSubagent)
        #expect(snapshot.mechanism == .apfsCopyOnWrite)
        #expect(FileManager.default.fileExists(atPath: snapshot.snapshotDirectoryURL.path))

        // Модифицируем файл внутри изолированного снапшота саб-агента [SA-1]
        let snapshotFileURL = snapshot.snapshotDirectoryURL.appendingPathComponent(Self.sharedFileName)
        #expect(FileManager.default.fileExists(atPath: snapshotFileURL.path))
        try Data(Self.mutatedContent.utf8).write(to: snapshotFileURL)

        // Родительский файл в основной рабочей области обязан остаться неизменным
        let parentTextAfterMutation = try String(contentsOf: parentFileURL, encoding: .utf8)
        #expect(parentTextAfterMutation == Self.originalContent)

        // Очистка снапшота удаляет временную рабочую копию
        try await service.removeSnapshot(snapshot)
        #expect(!FileManager.default.fileExists(atPath: snapshot.snapshotDirectoryURL.path))
    }

    @Test("AC-4: Creates real detached git worktree snapshot when workspace is a valid Git repository")
    func subagentGitWorktreeSnapshotIsolatesGitRepository() async throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let repoURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let worktreesRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: repoURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
        }

        let parentFileURL = repoURL.appendingPathComponent(Self.sharedFileName)
        try Data(Self.originalContent.utf8).write(to: parentFileURL)

        // Инициализируем реальный локальный Git-репозиторий с первым коммитом через общий хелпер
        try SandboxTestSupport.initializeGitRepository(
            at: repoURL,
            initialTrackedFileName: Self.sharedFileName
        )

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: repoURL.path),
            rootDirectoryURL: repoURL,
            capabilities: .defaultProjectCapabilities
        )

        let service = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let targetSubagent = AgentActorTag.subAgent(index: SandboxTestSupport.secondSubagentIndex)
        let snapshot = try await service.createSnapshot(for: targetSubagent, authority: authority)

        #expect(snapshot.actorTag == targetSubagent)
        #expect(snapshot.mechanism == .gitWorktree)
        #expect(FileManager.default.fileExists(atPath: snapshot.snapshotDirectoryURL.path))

        // Модифицируем файл внутри detached git worktree саб-агента [SA-2]
        let worktreeFileURL = snapshot.snapshotDirectoryURL.appendingPathComponent(Self.sharedFileName)
        try Data(Self.mutatedContent.utf8).write(to: worktreeFileURL)

        // Файл в основном Git-репозитории остаётся нетронутым
        let mainRepoText = try String(contentsOf: parentFileURL, encoding: .utf8)
        #expect(mainRepoText == Self.originalContent)

        try await service.removeSnapshot(snapshot)
        #expect(!FileManager.default.fileExists(atPath: snapshot.snapshotDirectoryURL.path))
    }
}

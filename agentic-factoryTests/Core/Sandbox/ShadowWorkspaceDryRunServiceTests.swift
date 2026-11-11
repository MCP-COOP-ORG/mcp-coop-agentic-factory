//
//  ShadowWorkspaceDryRunServiceTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Интеграционные SDD-тесты сервиса спекулятивного теневого прогона ShadowWorkspaceDryRunService: APFS clonefile изоляция живого воркспейса, расчёт SHA-256 дельты (+created/~modified/-deleted), предпросмотр диффа, Discard, атомарный Apply и блокировка мутаций ProtectedPathPolicy (con-runtime-microvm-shadow AC-6)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("ShadowWorkspaceDryRunService APFS CoW SDD Tests (AC-6)")
struct ShadowWorkspaceDryRunServiceTests {
    private static let shellPath = "/bin/sh"
    private static let shellFlag = "-c"

    @Test("AC-6: Runs mutating command inside APFS CoW shadow clone without touching live files, builds diff preview, supports Discard, and commits atomically on Apply")
    func isolatesMutationsInShadowCloneSupportsDiscardAndCommitsAtomically() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-shadow-cow-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let liveWorkspaceURL = tempRoot.appendingPathComponent("live-repo", isDirectory: true)
        let shadowStoreURL = tempRoot.appendingPathComponent("shadow-store", isDirectory: true)
        try FileManager.default.createDirectory(at: liveWorkspaceURL, withIntermediateDirectories: true)

        let existingFileURL = liveWorkspaceURL.appendingPathComponent("existing.txt")
        let obsoleteFileURL = liveWorkspaceURL.appendingPathComponent("obsolete.txt")
        let addedFileURL = liveWorkspaceURL.appendingPathComponent("added.txt")
        try Data("line1\noriginal\n".utf8).write(to: existingFileURL)
        try Data("to-be-removed\n".utf8).write(to: obsoleteFileURL)

        let service = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowStoreURL)
        let runner = SandboxProcessRunner(useSeatbeltWrapper: false)
        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: liveWorkspaceURL)

        let mutationScript = """
        printf 'brand-new\\n' > added.txt
        printf 'line1\\nupdated\\n' > existing.txt
        rm obsolete.txt
        """
        let commandSpec = SandboxCommandSpec(
            executablePath: Self.shellPath,
            arguments: [Self.shellFlag, mutationScript],
            workingDirectoryURL: liveWorkspaceURL
        )

        // 1. Первый теневой прогон -> проверка 100% неизменности живого воркспейса + предпросмотр диффа + Discard
        let firstOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: mutationScript,
            authority: authority,
            sandboxExecutor: runner
        )
        #expect(firstOutcome.executionResult.exitCode == 0)
        #expect(firstOutcome.delta.createdRelativePaths == ["added.txt"])
        #expect(firstOutcome.delta.modifiedRelativePaths == ["existing.txt"])
        #expect(firstOutcome.delta.deletedRelativePaths == ["obsolete.txt"])
        #expect(firstOutcome.delta.requiresManualReview)

        // Живой воркспейс обязан быть на 100% нетронут до Apply
        #expect(!FileManager.default.fileExists(atPath: addedFileURL.path))
        #expect(FileManager.default.fileExists(atPath: obsoleteFileURL.path))
        #expect(try String(contentsOf: existingFileURL, encoding: .utf8) == "line1\noriginal\n")

        let preview = await service.makeDiffPreview(for: firstOutcome.delta, liveWorkspaceRootURL: liveWorkspaceURL)
        #expect(preview.changedFiles.count == 3)
        #expect(preview.documentsByPath["added.txt"] != nil)
        #expect(preview.documentsByPath["existing.txt"] != nil)
        #expect(preview.documentsByPath["obsolete.txt"] != nil)

        await service.discardShadowWorkspace(firstOutcome.delta)
        #expect(!FileManager.default.fileExists(atPath: firstOutcome.delta.shadowRootURL.path))
        #expect(!FileManager.default.fileExists(atPath: addedFileURL.path))
        #expect(FileManager.default.fileExists(atPath: obsoleteFileURL.path))

        // 2. Повторный теневой прогон + атомарный commitDeltaToWorkspace -> все 3 изменения перенесены в живую папку
        let secondOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: mutationScript,
            authority: authority,
            sandboxExecutor: runner
        )
        try await service.commitDeltaToWorkspace(secondOutcome.delta, liveWorkspaceRootURL: liveWorkspaceURL)

        #expect(!FileManager.default.fileExists(atPath: secondOutcome.delta.shadowRootURL.path))
        #expect(try String(contentsOf: addedFileURL, encoding: .utf8) == "brand-new\n")
        #expect(try String(contentsOf: existingFileURL, encoding: .utf8) == "line1\nupdated\n")
        #expect(!FileManager.default.fileExists(atPath: obsoleteFileURL.path))
    }

    @Test("AC-6: Blocks shadow mutations targeting ProtectedPathPolicy (.env and .git/hooks) and purges shadow workspace")
    func blocksProtectedPathMutationsInsideShadowRun() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-shadow-protected-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let liveWorkspaceURL = tempRoot.appendingPathComponent("live-repo", isDirectory: true)
        let shadowStoreURL = tempRoot.appendingPathComponent("shadow-store", isDirectory: true)
        let hooksDirURL = liveWorkspaceURL.appendingPathComponent(".git/hooks", isDirectory: true)
        try FileManager.default.createDirectory(at: hooksDirURL, withIntermediateDirectories: true)

        let service = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowStoreURL)
        let runner = SandboxProcessRunner(useSeatbeltWrapper: false)
        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: liveWorkspaceURL)

        for forbiddenScript in [
            "printf 'SECRET=1\\n' > .env",
            "printf '#!/bin/sh\\nexit 0\\n' > .git/hooks/pre-commit"
        ] {
            let spec = SandboxCommandSpec(
                executablePath: Self.shellPath,
                arguments: [Self.shellFlag, forbiddenScript],
                workingDirectoryURL: liveWorkspaceURL
            )

            var caughtProtectedMutation = false
            do {
                _ = try await service.executeDryRun(
                    command: spec,
                    commandLine: forbiddenScript,
                    authority: authority,
                    sandboxExecutor: runner
                )
            } catch {
                if case .protectedPathMutationAttempt = error {
                    caughtProtectedMutation = true
                }
            }
            #expect(caughtProtectedMutation)
        }

        #expect(!FileManager.default.fileExists(atPath: liveWorkspaceURL.appendingPathComponent(".env").path))
        #expect(!FileManager.default.fileExists(atPath: hooksDirURL.appendingPathComponent("pre-commit").path))
        let remainingShadowDirs = (try? FileManager.default.contentsOfDirectory(atPath: shadowStoreURL.path)) ?? []
        #expect(remainingShadowDirs.isEmpty)
    }
}

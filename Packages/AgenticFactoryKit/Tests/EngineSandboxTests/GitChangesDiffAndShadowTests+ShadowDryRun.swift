// ABOUTME: EngineSandboxTests/GitChangesDiffAndShadowTests+ShadowDryRun.swift
// ROLE: Модульные тесты Swift Testing для ShadowWorkspaceDryRunService (APFS CoW dry-run, diff preview, Discard/Apply и защита ProtectedPathPolicy).
// BOUNDARIES: Запрещены внешние сетевые вызовы, запуск GUI-диалогов и модификация боевого профиля ~/.mcp-coop.
// CONTEXT: Выделенный набор тестов ShadowWorkspaceDryRunService в EngineSandboxTests.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("EngineSandbox ShadowWorkspaceDryRunService Tests")
struct ShadowWorkspaceDryRunTests {
    /// Локальный легковесный исполнитель `SandboxExecuting` для изолированной проверки `ShadowWorkspaceDryRunService`.
    private struct DirectProcessSandboxExecutor: SandboxExecuting {
        // Требование протокола SandboxExecuting.
        // swiftlint:disable async_without_await
        func execute(
            command: SandboxCommandSpec,
            authority: WorkspaceAuthority
        ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
            // swiftlint:enable async_without_await
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command.executablePath)
            process.arguments = command.arguments
            process.currentDirectoryURL = command.workingDirectoryURL
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            do {
                try process.run()
                let stdout = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                let stderr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return SandboxExecutionResult(
                    exitCode: process.terminationStatus,
                    stdout: stdout,
                    stderr: stderr
                )
            } catch {
                throw .processLaunchFailed(reason: error.localizedDescription)
            }
        }
    }

    @Test
    func `ShadowWorkspaceDryRunService isolates APFS CoW dry-runs, builds diff preview, supports Discard/Apply, and blocks ProtectedPathPolicy mutations`(
    ) async throws {
        let tempRoot = try GitChangesDiffAndShadowTests.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let ws = try makeShadowDryRunWorkspace(in: tempRoot)
        let service = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: ws.shadowStoreURL)
        let executor = DirectProcessSandboxExecutor()
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: ws.liveWorkspaceURL.path),
            rootDirectoryURL: ws.liveWorkspaceURL,
            capabilities: .defaultProjectCapabilities
        )

        let mutationScript = """
        printf 'brand-new\\n' > added.txt
        printf 'line1\\nupdated\\n' > existing.txt
        rm obsolete-dir/obsolete.txt
        """
        let commandSpec = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["-c", mutationScript],
            workingDirectoryURL: ws.liveWorkspaceURL
        )

        // 1. Первый dry-run -> живой воркспейс нетронут -> предпросмотр диффа -> Discard
        try await verifyShadowDryRunDiscardCycle(
            service: service,
            commandSpec: commandSpec,
            commandLine: mutationScript,
            authority: authority,
            liveWorkspaceURL: ws.liveWorkspaceURL,
            existingFileURL: ws.existingFileURL,
            addedFileURL: ws.addedFileURL,
            obsoleteFileURL: ws.obsoleteFileURL,
            executor: executor
        )

        // 2. Второй dry-run + атомарный commitDeltaToWorkspace (включая очистку опустевшей папки obsolete-dir)
        try await verifySecondDryRunAndCommit(
            service: service,
            commandSpec: commandSpec,
            commandLine: mutationScript,
            authority: authority,
            executor: executor,
            addedFileURL: ws.addedFileURL,
            existingFileURL: ws.existingFileURL,
            obsoleteFileURL: ws.obsoleteFileURL,
            nestedObsoleteDir: ws.nestedObsoleteDir
        )

        // 3. Блокировка мутаций ProtectedPathPolicy (.env и .git/hooks/pre-commit) внутри теневого клона
        try await verifyProtectedMutationsBlocked(
            service: service,
            authority: authority,
            liveWorkspaceURL: ws.liveWorkspaceURL,
            executor: executor
        )

        let remainingShadowDirs = (try? FileManager.default.contentsOfDirectory(atPath: ws.shadowStoreURL.path)) ?? []
        #expect(remainingShadowDirs.isEmpty)
    }

    private struct ShadowDryRunWorkspace {
        let liveWorkspaceURL: URL
        let shadowStoreURL: URL
        let existingFileURL: URL
        let obsoleteFileURL: URL
        let addedFileURL: URL
        let nestedObsoleteDir: URL
    }

    private func makeShadowDryRunWorkspace(in tempRoot: URL) throws -> ShadowDryRunWorkspace {
        let liveWorkspaceURL = tempRoot.appendingPathComponent("live-repo", isDirectory: true)
        let shadowStoreURL = tempRoot.appendingPathComponent("shadow-store", isDirectory: true)
        let hooksDirURL = liveWorkspaceURL.appendingPathComponent(".git/hooks", isDirectory: true)
        let nestedObsoleteDir = liveWorkspaceURL.appendingPathComponent("obsolete-dir", isDirectory: true)
        try FileManager.default.createDirectory(at: hooksDirURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: nestedObsoleteDir, withIntermediateDirectories: true)

        let existingFileURL = liveWorkspaceURL.appendingPathComponent("existing.txt")
        let obsoleteFileURL = nestedObsoleteDir.appendingPathComponent("obsolete.txt")
        let addedFileURL = liveWorkspaceURL.appendingPathComponent("added.txt")
        try Data("line1\noriginal\n".utf8).write(to: existingFileURL)
        try Data("to-be-removed\n".utf8).write(to: obsoleteFileURL)
        return ShadowDryRunWorkspace(
            liveWorkspaceURL: liveWorkspaceURL,
            shadowStoreURL: shadowStoreURL,
            existingFileURL: existingFileURL,
            obsoleteFileURL: obsoleteFileURL,
            addedFileURL: addedFileURL,
            nestedObsoleteDir: nestedObsoleteDir
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func verifySecondDryRunAndCommit(
        service: ShadowWorkspaceDryRunService,
        commandSpec: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        executor: DirectProcessSandboxExecutor,
        addedFileURL: URL,
        existingFileURL: URL,
        obsoleteFileURL: URL,
        nestedObsoleteDir: URL
    ) async throws {
        let secondOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: executor
        )
        let liveWorkspaceURL = addedFileURL.deletingLastPathComponent()
        try await service.commitDeltaToWorkspace(secondOutcome.delta, liveWorkspaceRootURL: liveWorkspaceURL)
        #expect(!FileManager.default.fileExists(atPath: secondOutcome.delta.shadowRootURL.path))
        #expect(try String(contentsOf: addedFileURL, encoding: .utf8) == "brand-new\n")
        #expect(try String(contentsOf: existingFileURL, encoding: .utf8) == "line1\nupdated\n")
        #expect(!FileManager.default.fileExists(atPath: obsoleteFileURL.path))
        #expect(!FileManager.default.fileExists(atPath: nestedObsoleteDir.path))
    }

    // swiftlint:disable:next function_parameter_count
    private func verifyShadowDryRunDiscardCycle(
        service: ShadowWorkspaceDryRunService,
        commandSpec: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        liveWorkspaceURL: URL,
        existingFileURL: URL,
        addedFileURL: URL,
        obsoleteFileURL: URL,
        executor: DirectProcessSandboxExecutor
    ) async throws {
        let firstOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: executor
        )
        #expect(firstOutcome.executionResult.exitCode == 0)
        #expect(firstOutcome.delta.createdRelativePaths == ["added.txt"])
        #expect(firstOutcome.delta.modifiedRelativePaths == ["existing.txt"])
        #expect(firstOutcome.delta.deletedRelativePaths == ["obsolete-dir/obsolete.txt"])
        #expect(firstOutcome.delta.requiresManualReview)

        #expect(!FileManager.default.fileExists(atPath: addedFileURL.path))
        #expect(FileManager.default.fileExists(atPath: obsoleteFileURL.path))
        #expect(try String(contentsOf: existingFileURL, encoding: .utf8) == "line1\noriginal\n")

        let preview = await service.makeDiffPreview(for: firstOutcome.delta, liveWorkspaceRootURL: liveWorkspaceURL)
        #expect(preview.changedFiles.count == 3)
        #expect(preview.documentsByPath["added.txt"] != nil)
        #expect(preview.documentsByPath["existing.txt"] != nil)
        #expect(preview.documentsByPath["obsolete-dir/obsolete.txt"] != nil)

        await service.discardShadowWorkspace(firstOutcome.delta)
        #expect(!FileManager.default.fileExists(atPath: firstOutcome.delta.shadowRootURL.path))
    }

    private func verifyProtectedMutationsBlocked(
        service: ShadowWorkspaceDryRunService,
        authority: WorkspaceAuthority,
        liveWorkspaceURL: URL,
        executor: DirectProcessSandboxExecutor
    ) async throws {
        for forbiddenScript in [
            "printf 'SECRET=1\\n' > .env",
            "printf '#!/bin/sh\\nexit 0\\n' > .git/hooks/pre-commit"
        ] {
            let forbiddenSpec = SandboxCommandSpec(
                executablePath: "/bin/sh",
                arguments: ["-c", forbiddenScript],
                workingDirectoryURL: liveWorkspaceURL
            )
            var caughtProtected = false
            do {
                _ = try await service.executeDryRun(
                    command: forbiddenSpec,
                    commandLine: forbiddenScript,
                    authority: authority,
                    sandboxExecutor: executor
                )
            } catch {
                if case .protectedPathMutationAttempt = error {
                    caughtProtected = true
                }
            }
            #expect(caughtProtected)
        }
    }
}

// ABOUTME: EngineSandboxTests/GitChangesDiffAndShadowTests.swift
// ROLE: Модульные тесты Swift Testing для SafeGitCommandRunner, GitStatusOutputParser, WorkspaceChangesScanner, Diff/Revert и ShadowWorkspaceDryRunService.
// BOUNDARIES: Запрещены внешние сетевые вызовы, запуск GUI-диалогов и модификация боевого профиля ~/.mcp-coop.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("EngineSandbox Git Engine, Scanner, Diff/Revert & Shadow CoW Tests")
struct GitChangesDiffAndShadowTests {
    private enum Fixtures {
        static let tempPrefix = "afkit-git-shadow-tests-"
        static let shellPath = "/bin/sh"
        static let shellFlag = "-c"
        static let stagedAddedPath = "Agents/AlphaConfig.swift"
        static let modifiedPath = "Core/MainService.swift"
        static let deletedPath = "Domain/LegacyModel.swift"
        static let untrackedAddedPath = "Features/ZebraView.swift"
        static let initialMainContent = "line 1\nline 2\nline 3\n"
        static let updatedMainContent = "line 1\nline 2 updated\nline 3\nline 4\n"
        static let legacyModelContent = "old 1\nold 2\n"
        static let untrackedZebraContent = "a\nb\nc\nd\n"
        static let stagedAlphaContent = "x\ny\n"
        static let binaryFileName = "BinaryPayload.bin"
        static let oversizedFileName = "OversizedPayload.txt"
        static let outsideSecretName = "outside-secret.txt"
        static let escapingSymlinkName = "escape-link.txt"
        static let asciiFillByte: UInt8 = 0x41
        static let oversizedExtraBytes: Int = 64
        static let gitInitArgs = ["init", "-q"]
        static let gitBareInitArgs = ["init", "--bare", "-q"]
        static let gitConfigUserEmailArgs = ["config", "user.email", "test@mcp-coop.local"]
        static let gitConfigUserNameArgs = ["config", "user.name", "MCP Coop Test"]
        static let gitAddAllArgs = ["add", "."]
        static let initialCommitMessage = "chore: initial commit"
        static let secondCommitMessage = "feat: add second local commit"
        static let shortTimeoutMilliseconds = 80
        static let slowGitAliasArgs = ["-c", "alias.hang=!sleep 5", "hang"]
    }

    /// Локальный легковесный исполнитель `SandboxExecuting` для изолированной проверки `ShadowWorkspaceDryRunService`.
    private struct DirectProcessSandboxExecutor: SandboxExecuting {
        func execute(
            command: SandboxCommandSpec,
            authority: WorkspaceAuthority
        ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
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

    private static func makeTempDirectory() throws -> URL {
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        return dirURL.resolvingSymlinksInPath().standardizedFileURL
    }

    private static func initializeGitRepo(at repoURL: URL, commitAll: Bool = true) {
        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: Fixtures.gitInitArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitConfigUserEmailArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitConfigUserNameArgs, in: repoURL)
        if commitAll {
            _ = runner.runGit(subcommandArguments: Fixtures.gitAddAllArgs, in: repoURL)
            _ = runner.runGit(
                subcommandArguments: ["commit", "-q", "-m", Fixtures.initialCommitMessage],
                in: repoURL
            )
        }
    }

    // MARK: - GitStatusOutputParser Pure Unit Tests

    @Test("GitStatusOutputParser parses porcelain=v1 -z (including R/C 2-slot entries), numstat -z, and unpushed log records")
    func gitStatusOutputParserHandlesPorcelainNumstatAndCommitLog() {
        let porcelainPayload = [
            "M  Core/Service.swift",
            "R  NewName.swift",
            "OldName.swift",
            "?? Untracked.md",
            " D Deleted.txt",
            "!! Ignored.log",
            "?? .DS_Store",
            ""
        ].joined(separator: "\0")

        let entries = GitStatusOutputParser.parsePorcelainV1Status(Data(porcelainPayload.utf8))
        #expect(entries.map(\.relativePath) == ["Core/Service.swift", "NewName.swift", "Untracked.md", "Deleted.txt"])
        #expect(entries.map(\.kind) == [.modified, .modified, .added, .deleted])

        let numstatPayload = ["12\t3\tCore/Service.swift", "-\t-\tAssets/Logo.png", "5\t1\t", "OldName.swift", "NewName.swift", ""].joined(separator: "\0")
        let numstatMap = GitStatusOutputParser.parseNumstatNullTerminated(Data(numstatPayload.utf8))
        #expect(numstatMap["Core/Service.swift"]?.added == 12)
        #expect(numstatMap["Core/Service.swift"]?.deleted == 3)
        #expect(numstatMap["Assets/Logo.png"]?.added == 0)
        #expect(numstatMap["Assets/Logo.png"]?.deleted == 0)
        #expect(numstatMap["NewName.swift"]?.added == 5)
        #expect(numstatMap["NewName.swift"]?.deleted == 1)

        let rawCommitLog = "\u{001E}abcdef1234567890\u{001F}abcdef1\u{001F}1700000000\u{001F}feat: parser split\n10\t2\tFileA.swift\n-\t-\tImage.png\n"
        let commits = GitStatusOutputParser.parseUnpushedCommitsLog(rawCommitLog)
        #expect(commits.count == 1)
        #expect(commits.first?.id == "abcdef1234567890")
        #expect(commits.first?.shortHash == "abcdef1")
        #expect(commits.first?.subject == "feat: parser split")
        #expect(commits.first?.addedLines == 10)
        #expect(commits.first?.deletedLines == 2)
    }

    // MARK: - SafeGitCommandRunner & WorkspaceChangesScanner

    @Test("SafeGitCommandRunner resolves unborn and committed branches and terminates hung subprocesses on timeout")
    func safeGitCommandRunnerBranchDetectionAndTimeout() throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let repoURL = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: repoURL) }

        let runner = SafeGitCommandRunner()
        #expect(!runner.isGitRepository(at: repoURL))
        #expect(runner.detectCurrentBranch(in: repoURL) == nil)

        Self.initializeGitRepo(at: repoURL, commitAll: false)
        #expect(runner.isGitRepository(at: repoURL))
        #expect(runner.detectCurrentBranch(in: repoURL)?.isEmpty == false)

        let timedOutOutput = runner.runGit(
            subcommandArguments: Fixtures.slowGitAliasArgs,
            in: repoURL,
            timeoutMilliseconds: Fixtures.shortTimeoutMilliseconds
        )
        #expect(timedOutOutput.wasTimedOut)
        #expect(!timedOutOutput.isSuccess)
        #expect(timedOutOutput.exitCode == SafeGitCommandTokens.timedOutExitCode)
    }

    @Test("WorkspaceChangesScanner scans Git changes (Added/Modified/Deleted), unpushed commits, and SafeGitCommandRunner pushes to bare remote")
    func gitChangesUnpushedCommitsAndSafePush() async throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let repoURL = try Self.makeTempDirectory()
        let bareRemoteURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: repoURL)
            try? FileManager.default.removeItem(at: bareRemoteURL)
        }

        let fm = FileManager.default
        let mainServiceURL = repoURL.appendingPathComponent(Fixtures.modifiedPath)
        let legacyModelURL = repoURL.appendingPathComponent(Fixtures.deletedPath)
        try fm.createDirectory(at: mainServiceURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createDirectory(at: legacyModelURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Fixtures.initialMainContent.utf8).write(to: mainServiceURL)
        try Data(Fixtures.legacyModelContent.utf8).write(to: legacyModelURL)
        Self.initializeGitRepo(at: repoURL, commitAll: true)

        let runner = SafeGitCommandRunner()
        let scanner = WorkspaceChangesScanner(gitRunner: runner)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: repoURL.path),
            rootDirectoryURL: repoURL,
            capabilities: .defaultProjectCapabilities
        )

        // 1. Вносим Added (staged + untracked), Modified и Deleted
        try Data(Fixtures.updatedMainContent.utf8).write(to: mainServiceURL)
        try fm.removeItem(at: legacyModelURL)

        let untrackedURL = repoURL.appendingPathComponent(Fixtures.untrackedAddedPath)
        try fm.createDirectory(at: untrackedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Fixtures.untrackedZebraContent.utf8).write(to: untrackedURL)

        let stagedURL = repoURL.appendingPathComponent(Fixtures.stagedAddedPath)
        try fm.createDirectory(at: stagedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Fixtures.stagedAlphaContent.utf8).write(to: stagedURL)
        _ = runner.runGit(subcommandArguments: ["add", Fixtures.stagedAddedPath], in: repoURL)

        let scanResult = await scanner.scanChanges(for: authority)
        #expect(scanResult.isGitRepository)
        #expect(scanResult.changedFiles.map(\.relativePath) == [
            Fixtures.stagedAddedPath,
            Fixtures.modifiedPath,
            Fixtures.deletedPath,
            Fixtures.untrackedAddedPath
        ])
        #expect(scanResult.unpushedCommits.count == 1)
        #expect(scanResult.unpushedCommits.first?.subject == Fixtures.initialCommitMessage)
        #expect(scanResult.unpushedCommits.first?.addedLines == 5)

        let byPath = Dictionary(uniqueKeysWithValues: scanResult.changedFiles.map { ($0.relativePath, $0) })
        #expect(byPath[Fixtures.stagedAddedPath]?.addedLines == 2)
        #expect(byPath[Fixtures.modifiedPath]?.addedLines == 2)
        #expect(byPath[Fixtures.modifiedPath]?.deletedLines == 1)
        #expect(byPath[Fixtures.deletedPath]?.deletedLines == 2)
        #expect(byPath[Fixtures.untrackedAddedPath]?.addedLines == 4)

        // 2. Откатываем все незакоммиченные рабочие изменения через WorkspaceChangesRevertService
        let revertService = WorkspaceChangesRevertService(gitRunner: runner)
        let revertedCount = revertService.revertAllFiles(scanResult.changedFiles, authority: authority)
        #expect(revertedCount == 4)

        let cleanAfterRevert = await scanner.scanChanges(for: authority)
        #expect(cleanAfterRevert.changedFiles.isEmpty)

        // 3. Подключаем локальный bare remote, пушим и проверяем обнуление unpushedCommits
        _ = runner.runGit(subcommandArguments: Fixtures.gitBareInitArgs, in: bareRemoteURL)
        _ = runner.runGit(subcommandArguments: ["remote", "add", "origin", bareRemoteURL.path], in: repoURL)

        let firstPush = runner.pushUnpushedCommits(in: repoURL, userHomeDirectoryURL: repoURL)
        #expect(firstPush.output.isSuccess)

        let afterFirstPush = await scanner.scanChanges(for: authority)
        #expect(afterFirstPush.unpushedCommits.isEmpty)

        // 4. Новый локальный коммит -> детекция unpushed -> повторный push
        try Data(Fixtures.updatedMainContent.utf8).write(to: mainServiceURL)
        _ = runner.runGit(subcommandArguments: ["add", Fixtures.modifiedPath], in: repoURL)
        _ = runner.runGit(
            subcommandArguments: ["commit", "-q", "-m", Fixtures.secondCommitMessage],
            in: repoURL
        )

        let afterSecondCommit = await scanner.scanChanges(for: authority)
        #expect(afterSecondCommit.unpushedCommits.count == 1)
        #expect(afterSecondCommit.unpushedCommits.first?.subject == Fixtures.secondCommitMessage)
        #expect(afterSecondCommit.unpushedCommits.first?.addedLines == 2)
        #expect(afterSecondCommit.unpushedCommits.first?.deletedLines == 1)

        let secondPush = runner.pushUnpushedCommits(in: repoURL, userHomeDirectoryURL: repoURL)
        #expect(secondPush.output.isSuccess)
        let afterSecondPush = await scanner.scanChanges(for: authority)
        #expect(afterSecondPush.unpushedCommits.isEmpty)
    }

    @Test("WorkspaceChangesScanner & WorkspaceFileDiffProvider handle APFS snapshot diffs, binary/oversized caps, and security warnings")
    func nonGitDiffProviderRevertAndSecurityWarnings() async throws {
        let baseProjectURL = try Self.makeTempDirectory()
        let worktreesRootURL = try Self.makeTempDirectory()
        let outsideURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: baseProjectURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
            try? FileManager.default.removeItem(at: outsideURL)
        }

        let baseKeepURL = baseProjectURL.appendingPathComponent("Keep.txt")
        let baseModURL = baseProjectURL.appendingPathComponent("Modify.txt")
        let baseDelURL = baseProjectURL.appendingPathComponent("Delete.txt")
        try Data("same\n".utf8).write(to: baseKeepURL)
        try Data("line1\nline2\n".utf8).write(to: baseModURL)
        try Data("bye1\nbye2\n".utf8).write(to: baseDelURL)

        let sessionID = UUID()
        let baseAuthority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: baseProjectURL.path),
            rootDirectoryURL: baseProjectURL,
            capabilities: .defaultProjectCapabilities
        )
        let snapshotService = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let snapshot = try await snapshotService.createSnapshot(for: .mainAgent, authority: baseAuthority)

        let snapshotRoot = snapshot.snapshotDirectoryURL
        try Data("line1\nline2-changed\nline3-added\n".utf8).write(to: snapshotRoot.appendingPathComponent("Modify.txt"))
        try FileManager.default.removeItem(at: snapshotRoot.appendingPathComponent("Delete.txt"))
        try Data("added1\n".utf8).write(to: snapshotRoot.appendingPathComponent("Added.txt"))

        // Добавляем бинарный файл, файл > 1 MB, .env и симлинк наружу
        try Data([Fixtures.asciiFillByte, SandboxTokens.nulByte, SandboxTokens.newlineByte]).write(
            to: snapshotRoot.appendingPathComponent(Fixtures.binaryFileName)
        )
        try Data(
            repeating: Fixtures.asciiFillByte,
            count: SandboxTokens.maxDiffableFileBytes + Fixtures.oversizedExtraBytes
        ).write(to: snapshotRoot.appendingPathComponent(Fixtures.oversizedFileName))
        try Data("SECRET=1\n".utf8).write(
            to: snapshotRoot.appendingPathComponent(ProtectedPathPolicy.dotenvFilePrefix)
        )

        let outsideSecretURL = outsideURL.appendingPathComponent(Fixtures.outsideSecretName)
        try Data("host-secret\n".utf8).write(to: outsideSecretURL)
        try FileManager.default.createSymbolicLink(
            at: snapshotRoot.appendingPathComponent(Fixtures.escapingSymlinkName),
            withDestinationURL: outsideSecretURL
        )

        let isolatedAuthority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: baseProjectURL.path),
            rootDirectoryURL: snapshotRoot,
            capabilities: .defaultProjectCapabilities,
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: baseProjectURL.path,
                baseBranchName: nil,
                isGitRepository: false,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: snapshot.snapshotDirectoryPath
            )
        )

        let scanner = WorkspaceChangesScanner()
        let result = await scanner.scanChanges(for: isolatedAuthority)
        let byPath = Dictionary(uniqueKeysWithValues: result.changedFiles.map { ($0.relativePath, $0) })

        #expect(byPath[Fixtures.escapingSymlinkName] == nil)
        #expect(byPath[Fixtures.binaryFileName]?.addedLines == 0)
        #expect(byPath[Fixtures.oversizedFileName]?.addedLines == 0)
        #expect(result.securityWarnings.contains(.protectedPathModified(relativePath: ProtectedPathPolicy.dotenvFilePrefix)))
        #expect(result.securityWarnings.contains {
            if case .symlinkEscapeBlocked = $0 { return true }
            return false
        })

        let diffProvider = WorkspaceFileDiffProvider()
        let modifyItem = try #require(byPath["Modify.txt"])
        let binaryItem = try #require(byPath[Fixtures.binaryFileName])
        let docs = diffProvider.buildDiffDocuments(for: [binaryItem, modifyItem], authority: isolatedAuthority)
        #expect(docs.count == 2)
        #expect(docs.first?.isBinary == true)
        #expect(docs.last?.isBinary == false)
        #expect(docs.last?.oldLines == ["line1", "line2"])
        #expect(docs.last?.newLines == ["line1", "line2-changed", "line3-added"])

        // Откат защищённого .env запрещён, а откат Modify.txt и Delete.txt восстанавливает базовые версии из родителя
        let revertService = WorkspaceChangesRevertService()
        let dotenvItem = try #require(byPath[ProtectedPathPolicy.dotenvFilePrefix])
        #expect(!revertService.revertFile(dotenvItem, authority: isolatedAuthority))

        let deleteItem = try #require(byPath["Delete.txt"])
        #expect(revertService.revertFile(modifyItem, authority: isolatedAuthority))
        #expect(revertService.revertFile(deleteItem, authority: isolatedAuthority))
        #expect(try String(contentsOf: snapshotRoot.appendingPathComponent("Modify.txt"), encoding: .utf8) == "line1\nline2\n")
        #expect(try String(contentsOf: snapshotRoot.appendingPathComponent("Delete.txt"), encoding: .utf8) == "bye1\nbye2\n")
    }

    // MARK: - ShadowWorkspaceDryRunService

    @Test("ShadowWorkspaceDryRunService isolates APFS CoW dry-runs, builds diff preview, supports Discard/Apply, and blocks ProtectedPathPolicy mutations")
    func shadowWorkspaceDryRunPreviewDiscardCommitAndProtectedGate() async throws {
        let tempRoot = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempRoot) }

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

        let service = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowStoreURL)
        let executor = DirectProcessSandboxExecutor()
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: liveWorkspaceURL.path),
            rootDirectoryURL: liveWorkspaceURL,
            capabilities: .defaultProjectCapabilities
        )

        let mutationScript = """
        printf 'brand-new\\n' > added.txt
        printf 'line1\\nupdated\\n' > existing.txt
        rm obsolete-dir/obsolete.txt
        """
        let commandSpec = SandboxCommandSpec(
            executablePath: Fixtures.shellPath,
            arguments: [Fixtures.shellFlag, mutationScript],
            workingDirectoryURL: liveWorkspaceURL
        )

        // 1. Первый dry-run -> живой воркспейс нетронут -> предпросмотр диффа -> Discard
        let firstOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: mutationScript,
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

        // 2. Второй dry-run + атомарный commitDeltaToWorkspace (включая очистку опустевшей папки obsolete-dir)
        let secondOutcome = try await service.executeDryRun(
            command: commandSpec,
            commandLine: mutationScript,
            authority: authority,
            sandboxExecutor: executor
        )
        try await service.commitDeltaToWorkspace(secondOutcome.delta, liveWorkspaceRootURL: liveWorkspaceURL)

        #expect(!FileManager.default.fileExists(atPath: secondOutcome.delta.shadowRootURL.path))
        #expect(try String(contentsOf: addedFileURL, encoding: .utf8) == "brand-new\n")
        #expect(try String(contentsOf: existingFileURL, encoding: .utf8) == "line1\nupdated\n")
        #expect(!FileManager.default.fileExists(atPath: obsoleteFileURL.path))
        #expect(!FileManager.default.fileExists(atPath: nestedObsoleteDir.path))

        // 3. Блокировка мутаций ProtectedPathPolicy (.env и .git/hooks/pre-commit) внутри теневого клона
        for forbiddenScript in [
            "printf 'SECRET=1\\n' > .env",
            "printf '#!/bin/sh\\nexit 0\\n' > .git/hooks/pre-commit"
        ] {
            let forbiddenSpec = SandboxCommandSpec(
                executablePath: Fixtures.shellPath,
                arguments: [Fixtures.shellFlag, forbiddenScript],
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

        let remainingShadowDirs = (try? FileManager.default.contentsOfDirectory(atPath: shadowStoreURL.path)) ?? []
        #expect(remainingShadowDirs.isEmpty)
    }

    @Test("SafeGitCommandRunner.sortBranchesWithMainFirst puts main first and deduplicates")
    func sortBranchesWithMainFirst() {
        let sorted = SafeGitCommandRunner.sortBranchesWithMainFirst(["zeta", "alpha", "main", "alpha"])
        #expect(sorted == ["main", "alpha", "zeta"])

        let withoutMain = SafeGitCommandRunner.sortBranchesWithMainFirst(["feature/b", "develop", "feature/a"])
        #expect(withoutMain == ["develop", "feature/a", "feature/b"])
    }
}

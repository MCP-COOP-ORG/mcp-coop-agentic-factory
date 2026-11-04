//
//  WorkspaceChangesScannerTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные и интеграционные SDD-тесты SafeGitCommandRunner и WorkspaceChangesScanner: детекция веток, Git status/numstat -z (Added / Modified / Deleted), APFS-снапшоты, сортировка A -> Z, пропуск бинарных и > 1 MB файлов, блокировка симлинк-побегов и предупреждения ProtectedPathPolicy (AC-1, AC-4, AC-5)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SafeGitCommandRunner & WorkspaceChangesScanner SDD Tests (AC-1, AC-4, AC-5)")
struct WorkspaceChangesScannerTests {
    private static let testPrefix = "mcpcoop-changes-scanner-tests-"

    // MARK: - Имена файлов и относительные пути (Zero Magic Strings)

    private static let stagedAddedRelativePath = "Agents/AlphaConfig.swift"
    private static let modifiedRelativePath = "Core/MainService.swift"
    private static let deletedRelativePath = "Domain/LegacyModel.swift"
    private static let untrackedAddedRelativePath = "Features/ZebraView.swift"

    private static let scratchFirstFilePath = "Alpha.txt"
    private static let scratchSecondFilePath = "Notes/Task.md"

    private static let snapshotUnchangedFileName = "KeepUnchanged.txt"
    private static let snapshotAddedFileName = "AddedInSnapshot.txt"
    private static let snapshotDeletedFileName = "DeleteMe.txt"
    private static let snapshotModifiedFileName = "ModifyMe.txt"

    private static let binaryFileName = "BinaryPayload.bin"
    private static let oversizedFileName = "OversizedPayload.txt"
    private static let outsideSecretFileName = "outside-secret.txt"
    private static let escapingSymlinkFileName = "escape-link.txt"

    // MARK: - Тестовое текстовое содержимое и ожидаемые счётчики строк (Zero Magic Numbers)

    private static let initialMainServiceContent = "line 1\nline 2\nline 3\n"
    private static let updatedMainServiceContent = "line 1\nline 2 updated\nline 3\nline 4\n"
    private static let legacyModelContent = "old 1\nold 2\n"
    private static let untrackedZebraContent = "a\nb\nc\nd\n"
    private static let stagedAlphaContent = "x\ny\n"

    private static let scratchSingleLineContent = "single line"
    private static let scratchThreeLineContent = "one\ntwo\nthree\n"

    private static let snapshotUnchangedContent = "unchanged line\n"
    private static let snapshotAddedContent = "new 1\nnew 2\n"
    private static let snapshotDeletedContent = "gone 1\ngone 2\ngone 3\n"
    private static let snapshotModifiedBeforeContent = "base 1\nbase 2\n"
    private static let snapshotModifiedAfterContent = "base 1\nbase 2 updated\nbase 3 added\n"

    private static let dotenvContent = "API_SECRET=12345\n"
    private static let outsideSecretContent = "host secret\n"
    private static let asciiFillByte: UInt8 = 0x41
    private static let oversizedExtraBytes: Int = 64

    private static let zeroLines: Int = 0
    private static let oneLine: Int = 1
    private static let twoLines: Int = 2
    private static let threeLines: Int = 3
    private static let fourLines: Int = 4
    private static let secondCommitMessage = "feat: add second local commit"
    private static let gitBareFlag = "--bare"
    private static let gitRemoteSubcommand = "remote"
    private static let gitRemoteAddAction = "add"
    private static let gitOriginRemoteName = "origin"
    private static let gitPushSubcommand = "push"
    private static let gitSetUpstreamFlag = "-u"

    @Test("AC-4: SafeGitCommandRunner detects Git repositories, resolves active branch name, and executes commands in sterile environment")
    func safeGitCommandRunnerDetectsRepositoryAndBranch() throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let nonGitURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let gitRepoURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: nonGitURL)
            try? FileManager.default.removeItem(at: gitRepoURL)
        }

        let runner = SafeGitCommandRunner()
        #expect(!runner.isGitRepository(at: nonGitURL))
        #expect(runner.detectCurrentBranch(in: nonGitURL) == nil)

        let trackedFileURL = gitRepoURL.appendingPathComponent(Self.scratchFirstFilePath)
        try Data(Self.scratchSingleLineContent.utf8).write(to: trackedFileURL)
        try SandboxTestSupport.initializeGitRepository(
            at: gitRepoURL,
            initialTrackedFileName: Self.scratchFirstFilePath
        )

        #expect(runner.isGitRepository(at: gitRepoURL))
        let detectedBranch = runner.detectCurrentBranch(in: gitRepoURL)
        #expect(detectedBranch != nil)
        #expect(detectedBranch?.isEmpty == false)

        let statusOutput = runner.runGit(
            subcommandArguments: [SandboxTokens.gitSubcommandStatus, SandboxTokens.gitFlagPorcelainV1],
            in: gitRepoURL
        )
        #expect(statusOutput.isSuccess)
        #expect(statusOutput.stdoutUTF8.isEmpty)
    }

    @Test("AC-1 & AC-4: WorkspaceChangesScanner scans Git repository for Added (untracked & staged), Modified, and Deleted files with A -> Z sorting")
    func gitRepositoryScanDetectsAddedModifiedDeletedAndSortsAlphabetically() async throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let repoURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer { try? FileManager.default.removeItem(at: repoURL) }

        let mainServiceURL = repoURL.appendingPathComponent(Self.modifiedRelativePath)
        let legacyModelURL = repoURL.appendingPathComponent(Self.deletedRelativePath)
        try FileManager.default.createDirectory(
            at: mainServiceURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: legacyModelURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.initialMainServiceContent.utf8).write(to: mainServiceURL)
        try Data(Self.legacyModelContent.utf8).write(to: legacyModelURL)

        try SandboxTestSupport.initializeGitRepository(
            at: repoURL,
            commitAllInitialFiles: true
        )

        // 1. Модифицируем отслеживаемый файл (+2 / -1)
        try Data(Self.updatedMainServiceContent.utf8).write(to: mainServiceURL)

        // 2. Удаляем отслеживаемый файл (0 / -2)
        try FileManager.default.removeItem(at: legacyModelURL)

        // 3. Создаём неотслеживаемый файл (+4 / 0)
        let untrackedURL = repoURL.appendingPathComponent(Self.untrackedAddedRelativePath)
        try FileManager.default.createDirectory(
            at: untrackedURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.untrackedZebraContent.utf8).write(to: untrackedURL)

        // 4. Создаём индексированный (staged) новый файл (+2 / 0)
        let stagedURL = repoURL.appendingPathComponent(Self.stagedAddedRelativePath)
        try FileManager.default.createDirectory(
            at: stagedURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.stagedAlphaContent.utf8).write(to: stagedURL)
        try SandboxTestSupport.runHostGit(
            arguments: [SandboxTestSupport.gitAddSubcommand, Self.stagedAddedRelativePath],
            in: repoURL
        )

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: repoURL.path),
            rootDirectoryURL: repoURL,
            capabilities: .defaultProjectCapabilities
        )

        let scanner = WorkspaceChangesScanner()
        let result = await scanner.scanChanges(for: authority)

        #expect(result.isGitRepository)
        #expect(result.detectedBranchName != nil)
        #expect(result.securityWarnings.isEmpty)

        // Проверяем строгий алфавитный порядок A -> Z по relativePath (AC-1)
        let expectedRelativePaths = [
            Self.stagedAddedRelativePath,
            Self.modifiedRelativePath,
            Self.deletedRelativePath,
            Self.untrackedAddedRelativePath
        ]
        #expect(result.changedFiles.map(\.relativePath) == expectedRelativePaths)

        let filesByPath = Dictionary(uniqueKeysWithValues: result.changedFiles.map { ($0.relativePath, $0) })

        let stagedFile = filesByPath[Self.stagedAddedRelativePath]
        #expect(stagedFile?.kind == .added)
        #expect(stagedFile?.addedLines == Self.twoLines)
        #expect(stagedFile?.deletedLines == Self.zeroLines)
        #expect(stagedFile?.workspaceRootPath == repoURL.path)

        let modifiedFile = filesByPath[Self.modifiedRelativePath]
        #expect(modifiedFile?.kind == .modified)
        #expect(modifiedFile?.addedLines == Self.twoLines)
        #expect(modifiedFile?.deletedLines == Self.oneLine)

        let deletedFile = filesByPath[Self.deletedRelativePath]
        #expect(deletedFile?.kind == .deleted)
        #expect(deletedFile?.addedLines == Self.zeroLines)
        #expect(deletedFile?.deletedLines == Self.twoLines)

        let untrackedFile = filesByPath[Self.untrackedAddedRelativePath]
        #expect(untrackedFile?.kind == .added)
        #expect(untrackedFile?.addedLines == Self.fourLines)
        #expect(untrackedFile?.deletedLines == Self.zeroLines)
    }

    @Test("AC-3 & AC-4: WorkspaceChangesScanner scans non-Git Scratch workspace and isolated APFS snapshot diff against base project")
    func nonGitScratchAndIsolatedAPFSSnapshotDiffScanning() async throws {
        let scratchURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let baseProjectURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let worktreesRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchURL)
            try? FileManager.default.removeItem(at: baseProjectURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
        }

        let scanner = WorkspaceChangesScanner()

        // 1. Сканирование автономной Scratch-песочницы (без Git)
        let scratchFirstURL = scratchURL.appendingPathComponent(Self.scratchFirstFilePath)
        let scratchSecondURL = scratchURL.appendingPathComponent(Self.scratchSecondFilePath)
        try FileManager.default.createDirectory(
            at: scratchSecondURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.scratchSingleLineContent.utf8).write(to: scratchFirstURL)
        try Data(Self.scratchThreeLineContent.utf8).write(to: scratchSecondURL)

        let scratchSessionID = UUID()
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchSessionID,
            mode: .scratch(sessionID: scratchSessionID),
            rootDirectoryURL: scratchURL
        )

        let scratchResult = await scanner.scanChanges(for: scratchAuthority)
        #expect(!scratchResult.isGitRepository)
        #expect(scratchResult.detectedBranchName == nil)
        #expect(scratchResult.changedFiles.map(\.relativePath) == [
            Self.scratchFirstFilePath,
            Self.scratchSecondFilePath
        ])
        #expect(scratchResult.changedFiles.first?.kind == .added)
        #expect(scratchResult.changedFiles.first?.addedLines == Self.oneLine)
        #expect(scratchResult.changedFiles.last?.addedLines == Self.threeLines)

        // 2. Сканирование изолированного APFS CoW-снапшота относительно базовой папки проекта
        try Data(Self.snapshotUnchangedContent.utf8).write(
            to: baseProjectURL.appendingPathComponent(Self.snapshotUnchangedFileName)
        )
        try Data(Self.snapshotDeletedContent.utf8).write(
            to: baseProjectURL.appendingPathComponent(Self.snapshotDeletedFileName)
        )
        try Data(Self.snapshotModifiedBeforeContent.utf8).write(
            to: baseProjectURL.appendingPathComponent(Self.snapshotModifiedFileName)
        )

        let projectSessionID = UUID()
        let baseAuthority = WorkspaceAuthority(
            sessionID: projectSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: baseProjectURL.path),
            rootDirectoryURL: baseProjectURL,
            capabilities: .defaultProjectCapabilities
        )
        let snapshotService = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let snapshot = try await snapshotService.createSnapshot(for: .mainAgent, authority: baseAuthority)

        // Вносим изменения внутри изолированного APFS-снапшота (базовая папка остаётся нетронутой)
        try Data(Self.snapshotAddedContent.utf8).write(
            to: snapshot.snapshotDirectoryURL.appendingPathComponent(Self.snapshotAddedFileName)
        )
        try FileManager.default.removeItem(
            at: snapshot.snapshotDirectoryURL.appendingPathComponent(Self.snapshotDeletedFileName)
        )
        try Data(Self.snapshotModifiedAfterContent.utf8).write(
            to: snapshot.snapshotDirectoryURL.appendingPathComponent(Self.snapshotModifiedFileName)
        )

        let isolatedAuthority = WorkspaceAuthority(
            sessionID: projectSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: baseProjectURL.path),
            rootDirectoryURL: snapshot.snapshotDirectoryURL,
            capabilities: .defaultProjectCapabilities,
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: baseProjectURL.path,
                baseBranchName: nil,
                isGitRepository: false,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: snapshot.snapshotDirectoryPath
            )
        )

        let snapshotDiffResult = await scanner.scanChanges(for: isolatedAuthority)
        #expect(!snapshotDiffResult.isGitRepository)
        #expect(snapshotDiffResult.changedFiles.map(\.relativePath) == [
            Self.snapshotAddedFileName,
            Self.snapshotDeletedFileName,
            Self.snapshotModifiedFileName
        ])

        let snapshotFilesByPath = Dictionary(
            uniqueKeysWithValues: snapshotDiffResult.changedFiles.map { ($0.relativePath, $0) }
        )
        #expect(snapshotFilesByPath[Self.snapshotAddedFileName]?.kind == .added)
        #expect(snapshotFilesByPath[Self.snapshotAddedFileName]?.addedLines == Self.twoLines)
        #expect(snapshotFilesByPath[Self.snapshotAddedFileName]?.deletedLines == Self.zeroLines)

        #expect(snapshotFilesByPath[Self.snapshotDeletedFileName]?.kind == .deleted)
        #expect(snapshotFilesByPath[Self.snapshotDeletedFileName]?.addedLines == Self.zeroLines)
        #expect(snapshotFilesByPath[Self.snapshotDeletedFileName]?.deletedLines == Self.threeLines)

        #expect(snapshotFilesByPath[Self.snapshotModifiedFileName]?.kind == .modified)
        #expect(snapshotFilesByPath[Self.snapshotModifiedFileName]?.addedLines == Self.twoLines)
        #expect(snapshotFilesByPath[Self.snapshotModifiedFileName]?.deletedLines == Self.oneLine)
    }

    @Test("AC-4 & AC-5: Skips line counting for binary (NUL byte) and > 1 MB files, detects ProtectedPathPolicy modifications, and blocks symlink escapes")
    func binaryAndOversizedCapsAndSecurityWarningsDetection() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let outsideURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: workspaceURL)
            try? FileManager.default.removeItem(at: outsideURL)
        }

        // 1. Бинарный файл с NUL-байтом (0x00) -> 0 строк
        let binaryURL = workspaceURL.appendingPathComponent(Self.binaryFileName)
        let binaryData = Data([
            Self.asciiFillByte,
            SandboxTokens.nulByte,
            Self.asciiFillByte,
            SandboxTokens.newlineByte
        ])
        try binaryData.write(to: binaryURL)

        // 2. Крупный файл > 1 MB (SandboxTokens.maxDiffableFileBytes) -> 0 строк
        let oversizedURL = workspaceURL.appendingPathComponent(Self.oversizedFileName)
        let oversizedData = Data(
            repeating: Self.asciiFillByte,
            count: SandboxTokens.maxDiffableFileBytes + Self.oversizedExtraBytes
        )
        try oversizedData.write(to: oversizedURL)

        // 3. Модификация защищённого файла .env (ProtectedPathPolicy / CVE-2026-48124)
        let dotenvURL = workspaceURL.appendingPathComponent(ProtectedPathPolicy.dotenvFilePrefix)
        try Data(Self.dotenvContent.utf8).write(to: dotenvURL)

        // 4. Симлинк, ведущий наружу за пределы корневой директории сессии
        let outsideSecretURL = outsideURL.appendingPathComponent(Self.outsideSecretFileName)
        try Data(Self.outsideSecretContent.utf8).write(to: outsideSecretURL)
        let escapingSymlinkURL = workspaceURL.appendingPathComponent(Self.escapingSymlinkFileName)
        try FileManager.default.createSymbolicLink(
            at: escapingSymlinkURL,
            withDestinationURL: outsideSecretURL
        )

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceURL
        )

        let scanner = WorkspaceChangesScanner()
        let result = await scanner.scanChanges(for: authority)

        let filesByPath = Dictionary(uniqueKeysWithValues: result.changedFiles.map { ($0.relativePath, $0) })

        // Симлинк-побег обязан быть отброшен из списка файлов
        #expect(filesByPath[Self.escapingSymlinkFileName] == nil)

        // Бинарный и превышающий 1 МБ файлы получают безопасные 0 строк без зависаний
        #expect(filesByPath[Self.binaryFileName]?.addedLines == Self.zeroLines)
        #expect(filesByPath[Self.oversizedFileName]?.addedLines == Self.zeroLines)

        // Проверяем предупреждения безопасности: модификация .env и блокировка симлинк-побега
        #expect(result.securityWarnings.contains(.protectedPathModified(relativePath: ProtectedPathPolicy.dotenvFilePrefix)))
        #expect(result.securityWarnings.contains { warning in
            if case .symlinkEscapeBlocked = warning {
                return true
            }
            return false
        })
    }

    @Test("AC-9: WorkspaceChangesScanner collects unpushed commits with +N / -M line stats for local and upstream-tracked repositories")
    func gitRepositoryScanCollectsUnpushedCommitsWithLineStats() async throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let repoURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        let bareRemoteURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testPrefix)
        defer {
            try? FileManager.default.removeItem(at: repoURL)
            try? FileManager.default.removeItem(at: bareRemoteURL)
        }

        // 1. Инициализируем локальный репозиторий с первым коммитом (+3 / 0)
        let mainServiceURL = repoURL.appendingPathComponent(Self.modifiedRelativePath)
        try FileManager.default.createDirectory(
            at: mainServiceURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.initialMainServiceContent.utf8).write(to: mainServiceURL)
        try SandboxTestSupport.initializeGitRepository(
            at: repoURL,
            commitAllInitialFiles: true
        )

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: repoURL.path),
            rootDirectoryURL: repoURL,
            capabilities: .defaultProjectCapabilities
        )
        let scanner = WorkspaceChangesScanner()

        // В локальном репозитории без remote первый коммит отображается как незапушенный
        let localOnlyResult = await scanner.scanChanges(for: authority)
        #expect(localOnlyResult.unpushedCommits.count == Self.oneLine)
        #expect(localOnlyResult.unpushedCommits.first?.subject == SandboxTestSupport.initialCommitMessage)
        #expect(localOnlyResult.unpushedCommits.first?.addedLines == Self.threeLines)
        #expect(localOnlyResult.unpushedCommits.first?.deletedLines == Self.zeroLines)

        // 2. Создаём bare-репозиторий origin и пушим первый коммит с установкой upstream (-u)
        try SandboxTestSupport.runHostGit(
            arguments: [SandboxTestSupport.gitInitSubcommand, Self.gitBareFlag, SandboxTestSupport.gitQuietFlag],
            in: bareRemoteURL
        )
        try SandboxTestSupport.runHostGit(
            arguments: [Self.gitRemoteSubcommand, Self.gitRemoteAddAction, Self.gitOriginRemoteName, bareRemoteURL.path],
            in: repoURL
        )
        let branchName = localOnlyResult.detectedBranchName ?? SandboxTokens.gitFallbackDefaultBranchName
        try SandboxTestSupport.runHostGit(
            arguments: [Self.gitPushSubcommand, SandboxTestSupport.gitQuietFlag, Self.gitSetUpstreamFlag, Self.gitOriginRemoteName, branchName],
            in: repoURL
        )

        // После git push список незапушенных коммитов обязан стать пустым
        let pushedResult = await scanner.scanChanges(for: authority)
        #expect(pushedResult.unpushedCommits.isEmpty)

        // 3. Делаем новый локальный коммит (+2 / -1) поверх запушенного HEAD
        try Data(Self.updatedMainServiceContent.utf8).write(to: mainServiceURL)
        try SandboxTestSupport.runHostGit(
            arguments: [SandboxTestSupport.gitAddSubcommand, Self.modifiedRelativePath],
            in: repoURL
        )
        try SandboxTestSupport.runHostGit(
            arguments: [
                SandboxTestSupport.gitCommitSubcommand,
                SandboxTestSupport.gitQuietFlag,
                SandboxTestSupport.gitCommitMessageFlag,
                Self.secondCommitMessage
            ],
            in: repoURL
        )

        let unpushedAfterSecondCommit = await scanner.scanChanges(for: authority)
        #expect(unpushedAfterSecondCommit.changedFiles.isEmpty)
        #expect(unpushedAfterSecondCommit.unpushedCommits.count == Self.oneLine)
        #expect(unpushedAfterSecondCommit.unpushedCommits.first?.subject == Self.secondCommitMessage)
        #expect(unpushedAfterSecondCommit.unpushedCommits.first?.addedLines == Self.twoLines)
        #expect(unpushedAfterSecondCommit.unpushedCommits.first?.deletedLines == Self.oneLine)
        #expect((unpushedAfterSecondCommit.unpushedCommits.first?.shortHash.count ?? Self.zeroLines) >= AgentChangeSyntaxTokens.commitShortHashMaxLength)

        // 4. Безопасный пуш через SafeGitCommandRunner.pushUnpushedCommits отправляет коммит в bare remote и очищает unpushedCommits
        let runner = SafeGitCommandRunner()
        let pushResult = runner.pushUnpushedCommits(in: repoURL, userHomeDirectoryURL: repoURL)
        #expect(pushResult.output.isSuccess)
        #expect(pushResult.branchName == branchName)

        let afterSafePushResult = await scanner.scanChanges(for: authority)
        #expect(afterSafePushResult.unpushedCommits.isEmpty)
    }
}

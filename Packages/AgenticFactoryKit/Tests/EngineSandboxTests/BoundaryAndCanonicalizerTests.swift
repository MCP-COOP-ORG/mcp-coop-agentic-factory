// ABOUTME: EngineSandboxTests/BoundaryAndCanonicalizerTests.swift
// ROLE: Модульные тесты Swift Testing для PathCanonicalizer, ScratchWorkspaceProvider, WorkspaceSafeFileWalker и WorkspaceSnapshotService.
// BOUNDARIES: Запрещены внешние сетевые вызовы, запуск GUI-диалогов и модификация боевого профиля ~/.mcp-coop.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("EngineSandbox Boundary, Scratch, SafeFileWalker & Snapshot Tests")
struct BoundaryAndCanonicalizerTests {
    private enum Fixtures {
        static let tempPrefix = "afkit-boundary-tests-"
        static let permissionMask: Int = 0o777
        static let outsideSecretFileName = "outside-secret.txt"
        static let outsideSecretContent = "top-secret-host-token"
        static let escapeSymlinkName = "escape-link"
        static let nestedMissingUnderSymlink = "escape-dir-link/new-subdir/payload.txt"
        static let escapeDirSymlinkName = "escape-dir-link"
        static let traversalRelativePath = "../../etc/passwd"
        static let validSourceRelativePath = "Sources/App.swift"
        static let gitHooksScriptRelativePath = ".git/hooks/pre-commit"
        static let gitConfigRelativePath = ".git/config"
        static let agentsRulesRelativePath = ".agents/rules/AGENTS.md"
        static let dotenvLocalRelativePath = ".env.local"
        static let draftPlanFileName = "draft-plan.md"
        static let draftPlanContent = "# Scratch Draft Plan\n"
        static let sharedFileName = "SharedModel.swift"
        static let originalModelContent = "struct SharedModel { let version = 1 }\n"
        static let mutatedModelContent = "struct SharedModel { let version = 2 }\n"
        static let gitignoreFileName = ".gitignore"
        static let gitignoreContent = "# Ignored build output\nCustomIgnoredDir/\n"
        static let customIgnoredFileRelativePath = "CustomIgnoredDir/Ignored.swift"
        static let nodeModulesFileRelativePath = "node_modules/pkg/index.js"
        static let sshKeyFileName = "id_ed25519"
        static let validDocRelativePath = "Docs/Guide.md"
        static let swiftFilterPattern = "*.swift"
        static let explorerAgentID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        static let implementerAgentID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        static let gitInitArgs = ["init", "-q"]
        static let gitConfigUserEmailArgs = ["config", "user.email", "test@mcp-coop.local"]
        static let gitConfigUserNameArgs = ["config", "user.name", "MCP Coop Test"]
        static let gitAddAllArgs = ["add", "."]
        static let gitInitialCommitArgs = ["commit", "-q", "-m", "chore: initial commit"]
    }

    private static func makeTempDirectory() throws -> URL {
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        return dirURL.resolvingSymlinksInPath().standardizedFileURL
    }

    private static func initializeGitRepo(at repoURL: URL) {
        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: Fixtures.gitInitArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitConfigUserEmailArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitConfigUserNameArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitAddAllArgs, in: repoURL)
        _ = runner.runGit(subcommandArguments: Fixtures.gitInitialCommitArgs, in: repoURL)
    }

    // MARK: - PathCanonicalizer

    @Test
    func `PathCanonicalizer rejects lexical traversal (../../) and enforces WorkspaceCapability bitmask`() throws {
        let workspaceURL = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()
        let traversalURL = workspaceURL.appendingPathComponent(Fixtures.traversalRelativePath)

        do {
            _ = try canonicalizer.validatePath(traversalURL, intent: .read, authority: authority)
            Issue.record("Expected pathOutsideBoundary for traversal")
        } catch {
            if case .pathOutsideBoundary = error {
                // Ожидаемое отклонение выхода за пределы корня
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }

        let readOnlyAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL,
            capabilities: [.readWorkspace]
        )
        let validSourceURL = workspaceURL.appendingPathComponent(Fixtures.validSourceRelativePath)

        #expect(throws: SandboxExecutionError.capabilityDenied(required: .writeWorkspace)) {
            _ = try canonicalizer.validatePath(validSourceURL, intent: .write, authority: readOnlyAuthority)
        }
        #expect(throws: SandboxExecutionError.capabilityDenied(required: .executeSandboxedTool)) {
            _ = try canonicalizer.validatePath(validSourceURL, intent: .execute, authority: readOnlyAuthority)
        }
    }

    @Test
    func `PathCanonicalizer detects and blocks direct and parent-directory symlink escapes`() throws {
        let workspaceURL = try Self.makeTempDirectory()
        let outsideDirURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: workspaceURL)
            try? FileManager.default.removeItem(at: outsideDirURL)
        }

        let outsideFileURL = outsideDirURL.appendingPathComponent(Fixtures.outsideSecretFileName)
        try Data(Fixtures.outsideSecretContent.utf8).write(to: outsideFileURL)

        let fileSymlinkURL = workspaceURL.appendingPathComponent(Fixtures.escapeSymlinkName)
        try FileManager.default.createSymbolicLink(at: fileSymlinkURL, withDestinationURL: outsideFileURL)

        let dirSymlinkURL = workspaceURL.appendingPathComponent(Fixtures.escapeDirSymlinkName)
        try FileManager.default.createSymbolicLink(at: dirSymlinkURL, withDestinationURL: outsideDirURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()

        for escapingURL in [
            fileSymlinkURL,
            workspaceURL.appendingPathComponent(Fixtures.nestedMissingUnderSymlink)
        ] {
            var didCatchSymlinkEscape = false
            do {
                _ = try canonicalizer.validatePath(escapingURL, intent: .write, authority: authority)
            } catch {
                if case .symlinkEscapeDetected = error {
                    didCatchSymlinkEscape = true
                }
            }
            #expect(didCatchSymlinkEscape)
        }
    }

    @Test
    func `PathCanonicalizer blocks write mutations to ProtectedPathPolicy paths while permitting read and source writes`(
    ) throws {
        let workspaceURL = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()

        let protectedPaths = [
            Fixtures.gitHooksScriptRelativePath,
            Fixtures.gitConfigRelativePath,
            Fixtures.agentsRulesRelativePath,
            Fixtures.dotenvLocalRelativePath
        ]

        for relPath in protectedPaths {
            let candidateURL = workspaceURL.appendingPathComponent(relPath)
            #expect(throws: SandboxExecutionError.protectedPathMutationAttempt(relativePath: relPath)) {
                _ = try canonicalizer.validatePath(candidateURL, intent: .write, authority: authority)
            }
        }

        let readRulesURL = try canonicalizer.validatePath(
            workspaceURL.appendingPathComponent(Fixtures.agentsRulesRelativePath),
            intent: .read,
            authority: authority
        )
        #expect(readRulesURL.path.hasSuffix(Fixtures.agentsRulesRelativePath))

        let writeSourceURL = try canonicalizer.validatePath(
            workspaceURL.appendingPathComponent(Fixtures.validSourceRelativePath),
            intent: .write,
            authority: authority
        )
        #expect(writeSourceURL.path.hasSuffix(Fixtures.validSourceRelativePath))
        #expect(
            PathCanonicalizer.relativePath(fromRootPath: workspaceURL.path, toTargetPath: writeSourceURL.path)
                == Fixtures.validSourceRelativePath
        )
        #expect(PathCanonicalizer.relativePath(fromRootPath: workspaceURL.path, toTargetPath: workspaceURL.path)
            .isEmpty)
    }

    // MARK: - ScratchWorkspaceProvider

    @Test
    func `ScratchWorkspaceProvider provisions 0o700 scratch directory, promotes to project, and cleans up empty sessions`(
    ) throws {
        let scratchBaseURL = try Self.makeTempDirectory()
        let projectTargetURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: scratchBaseURL)
            try? FileManager.default.removeItem(at: projectTargetURL)
        }

        let provider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchBaseURL)

        // 1. Пустая Scratch-сессия создаётся с правами 0o700 и удаляется при cleanup
        let emptySessionID = UUID()
        let emptyAuthority = try provider.provisionScratchWorkspace(sessionID: emptySessionID)
        #expect(emptyAuthority.sessionID == emptySessionID)
        #expect(emptyAuthority.mode.isScratch)

        let rootAttrs = try FileManager.default.attributesOfItem(atPath: emptyAuthority.rootDirectoryURL.path)
        let rootPerms = (rootAttrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((rootPerms & Fixtures.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        let sandboxHomeURL = emptyAuthority.rootDirectoryURL.appendingPathComponent(
            SandboxTokens.sandboxHomeSubfolderName,
            isDirectory: true
        )
        let homeAttrs = try FileManager.default.attributesOfItem(atPath: sandboxHomeURL.path)
        let homePerms = (homeAttrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((homePerms & Fixtures.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        #expect(provider.cleanupEmptyScratchDirectoryIfNeeded(for: emptyAuthority))
        #expect(!FileManager.default.fileExists(atPath: emptyAuthority.rootDirectoryURL.path))

        // 2. Непустая Scratch-сессия сохраняет пользовательский файл и переносит его при промоушене в проект
        let activeScratch = try provider.provisionScratchWorkspace()
        let draftURL = activeScratch.rootDirectoryURL.appendingPathComponent(Fixtures.draftPlanFileName)
        try Data(Fixtures.draftPlanContent.utf8).write(to: draftURL)

        #expect(!provider.cleanupEmptyScratchDirectoryIfNeeded(for: activeScratch))

        let promoted = try provider.promoteScratchToProject(
            authority: activeScratch,
            targetProjectURL: projectTargetURL
        )
        #expect(!promoted.mode.isScratch)
        #expect(!promoted.isWorkspaceTrusted)
        #expect(promoted.capabilities == .defaultProjectCapabilities)
        #expect(!provider.cleanupEmptyScratchDirectoryIfNeeded(for: promoted))

        let copiedDraftURL = promoted.rootDirectoryURL.appendingPathComponent(Fixtures.draftPlanFileName)
        #expect(try String(contentsOf: copiedDraftURL, encoding: .utf8) == Fixtures.draftPlanContent)
        #expect(
            !FileManager.default.fileExists(
                atPath: promoted.rootDirectoryURL.appendingPathComponent(SandboxTokens.sandboxHomeSubfolderName).path
            )
        )
    }

    // MARK: - WorkspaceSafeFileWalker

    @Test
    func `WorkspaceSafeFileWalker enumerates safe files while skipping symlinks, secrets, ignored folders, and .gitignore`(
    ) throws {
        let workspaceURL = try Self.makeTempDirectory()
        let outsideURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: workspaceURL)
            try? FileManager.default.removeItem(at: outsideURL)
        }

        let fm = FileManager.default
        let validSourceURL = workspaceURL.appendingPathComponent(Fixtures.validSourceRelativePath)
        let validDocURL = workspaceURL.appendingPathComponent(Fixtures.validDocRelativePath)
        let ignoredByGitignoreURL = workspaceURL.appendingPathComponent(Fixtures.customIgnoredFileRelativePath)
        let nodeModulesFileURL = workspaceURL.appendingPathComponent(Fixtures.nodeModulesFileRelativePath)
        let dotenvURL = workspaceURL.appendingPathComponent(Fixtures.dotenvLocalRelativePath)
        let sshKeyURL = workspaceURL.appendingPathComponent(Fixtures.sshKeyFileName)

        for fileURL in [validSourceURL, validDocURL, ignoredByGitignoreURL, nodeModulesFileURL] {
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Fixtures.originalModelContent.utf8).write(to: fileURL)
        }
        try Data(Fixtures.gitignoreContent.utf8).write(
            to: workspaceURL.appendingPathComponent(Fixtures.gitignoreFileName)
        )
        try Data(Fixtures.outsideSecretContent.utf8).write(to: dotenvURL)
        try Data(Fixtures.outsideSecretContent.utf8).write(to: sshKeyURL)

        let outsideFileURL = outsideURL.appendingPathComponent(Fixtures.outsideSecretFileName)
        try Data(Fixtures.outsideSecretContent.utf8).write(to: outsideFileURL)
        try fm.createSymbolicLink(
            at: workspaceURL.appendingPathComponent(Fixtures.escapeSymlinkName),
            withDestinationURL: outsideFileURL
        )

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        let allSafeFiles = WorkspaceSafeFileWalker.walkFiles(in: authority)
        let relativePaths = Set(allSafeFiles.map(\.relativePath))
        #expect(relativePaths.contains(Fixtures.validSourceRelativePath))
        #expect(relativePaths.contains(Fixtures.validDocRelativePath))
        #expect(!relativePaths.contains(Fixtures.customIgnoredFileRelativePath))
        #expect(!relativePaths.contains(Fixtures.nodeModulesFileRelativePath))
        #expect(!relativePaths.contains(Fixtures.dotenvLocalRelativePath))
        #expect(!relativePaths.contains(Fixtures.sshKeyFileName))
        #expect(!relativePaths.contains(Fixtures.escapeSymlinkName))

        let swiftOnly = WorkspaceSafeFileWalker.walkFiles(
            in: authority,
            filePattern: Fixtures.swiftFilterPattern
        )
        #expect(swiftOnly.map(\.relativePath) == [Fixtures.validSourceRelativePath])

        let rootChildren = WorkspaceSafeFileWalker.childEntries(
            in: workspaceURL,
            workspaceAuthority: authority
        )
        #expect(rootChildren.map(\.relativePath) == ["CustomIgnoredDir", "Docs", "Sources"])
    }

    // MARK: - WorkspaceSnapshotService

    @Test
    func `WorkspaceSnapshotService creates isolated APFS CoW and detached git worktree snapshots and enforces createWorktree capability`(
    ) async throws {
        let nonGitURL = try Self.makeTempDirectory()
        let gitRepoURL = try Self.makeTempDirectory()
        let worktreesRootURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: nonGitURL)
            try? FileManager.default.removeItem(at: gitRepoURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
        }

        let service = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)

        // 1. Отказ без права .createWorktree (например, для Scratch)
        let scratchID = UUID()
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchID,
            mode: .scratch(sessionID: scratchID),
            rootDirectoryURL: nonGitURL
        )
        await #expect(throws: SandboxExecutionError.capabilityDenied(required: .createWorktree)) {
            _ = try await service.createSnapshot(for: .defaultRoot, authority: scratchAuthority)
        }

        // 2. APFS Copy-on-Write снапшот для обычной папки без Git
        try await verifyAPFSSnapshotLifecycle(service: service, nonGitURL: nonGitURL)

        // 3. Реальный detached git worktree снапшот для Git-репозитория
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }
        let gitSharedURL = gitRepoURL.appendingPathComponent(Fixtures.sharedFileName)
        try Data(Fixtures.originalModelContent.utf8).write(to: gitSharedURL)
        Self.initializeGitRepo(at: gitRepoURL)

        let metadata = service.detectCheckoutMetadata(for: gitRepoURL)
        #expect(metadata.isGitRepository)
        #expect(metadata.branchName?.isEmpty == false)

        let gitAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: gitRepoURL.path),
            rootDirectoryURL: gitRepoURL,
            capabilities: .defaultProjectCapabilities
        )
        let worktreeSnapshot = try await service.createSnapshot(
            for: Fixtures.implementerAgentID,
            authority: gitAuthority
        )
        #expect(worktreeSnapshot.mechanism == .gitWorktree)
        try Data(Fixtures.mutatedModelContent.utf8).write(
            to: worktreeSnapshot.snapshotDirectoryURL.appendingPathComponent(Fixtures.sharedFileName)
        )
        #expect(try String(contentsOf: gitSharedURL, encoding: .utf8) == Fixtures.originalModelContent)
        try await service.removeSnapshot(worktreeSnapshot)
        #expect(!FileManager.default.fileExists(atPath: worktreeSnapshot.snapshotDirectoryURL.path))
    }

    private func verifyAPFSSnapshotLifecycle(service: WorkspaceSnapshotService, nonGitURL: URL) async throws {
        let nonGitSharedURL = nonGitURL.appendingPathComponent(Fixtures.sharedFileName)
        try Data(Fixtures.originalModelContent.utf8).write(to: nonGitSharedURL)
        #expect(service.detectCheckoutMetadata(for: nonGitURL) == (false, nil))

        let nonGitAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: nonGitURL.path),
            rootDirectoryURL: nonGitURL,
            capabilities: .defaultProjectCapabilities
        )
        let apfsSnapshot = try await service.createSnapshot(
            for: Fixtures.explorerAgentID,
            authority: nonGitAuthority
        )
        #expect(apfsSnapshot.mechanism == .apfsCopyOnWrite)
        try Data(Fixtures.mutatedModelContent.utf8).write(
            to: apfsSnapshot.snapshotDirectoryURL.appendingPathComponent(Fixtures.sharedFileName)
        )
        #expect(try String(contentsOf: nonGitSharedURL, encoding: .utf8) == Fixtures.originalModelContent)
        try await service.removeSnapshot(apfsSnapshot)
        #expect(!FileManager.default.fileExists(atPath: apfsSnapshot.snapshotDirectoryURL.path))
    }

    @Test
    func `WorkspaceSnapshotService serializes concurrent git worktree creation and force removal`() async throws {
        let worktreesRoot = try Self.makeTempDirectory()
        let gitRepoURL = try Self.makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: worktreesRoot)
            try? FileManager.default.removeItem(at: gitRepoURL)
        }

        try Data(Fixtures.originalModelContent.utf8).write(
            to: gitRepoURL.appendingPathComponent(Fixtures.sharedFileName)
        )
        Self.initializeGitRepo(at: gitRepoURL)

        let service = WorkspaceSnapshotService(worktreesRootURL: worktreesRoot)
        let authA = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: gitRepoURL.path),
            rootDirectoryURL: gitRepoURL,
            capabilities: .defaultProjectCapabilities
        )
        let authB = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: gitRepoURL.path),
            rootDirectoryURL: gitRepoURL,
            capabilities: .defaultProjectCapabilities
        )

        async let snapA = service.createSnapshot(for: .defaultRoot, authority: authA)
        async let snapB = service.createSnapshot(for: .defaultRoot, authority: authB)
        let (resolvedA, resolvedB) = try await (snapA, snapB)

        #expect(resolvedA.mechanism == .gitWorktree)
        #expect(resolvedB.mechanism == .gitWorktree)
        #expect(FileManager.default.fileExists(atPath: resolvedA.snapshotDirectoryURL.path))
        #expect(FileManager.default.fileExists(atPath: resolvedB.snapshotDirectoryURL.path))

        try await service.removeSnapshot(resolvedA)
        try await service.removeSnapshot(resolvedB)
        #expect(!FileManager.default.fileExists(atPath: resolvedA.snapshotDirectoryURL.path))
        #expect(!FileManager.default.fileExists(atPath: resolvedB.snapshotDirectoryURL.path))
    }
}

//
//  ScratchWorkspaceProviderTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты провайдера изолированных Scratch-сессий (0o700) и повышения сессии до папки проекта (AC-1 / Zero Magic Numbers & Strings)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("ScratchWorkspaceProvider SDD Tests (AC-1)")
struct ScratchWorkspaceProviderTests {
    private static let testDirectoryPrefix = "mcpcoop-scratch-tests-"
    private static let sampleArtifactFileName = "draft-plan.md"
    private static let sampleArtifactContent = "# Scratch Draft Plan"

    @Test("AC-1: Provisions isolated Scratch workspace and .sandbox-home with strict 0o700 POSIX permissions")
    func provisionScratchWorkspaceEnforcesOwnerOnlyPermissions() throws {
        let tempBaseURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: tempBaseURL) }

        let provider = ScratchWorkspaceProvider(baseSupportDirectoryURL: tempBaseURL)
        let sessionID = UUID()
        let authority = try provider.provisionScratchWorkspace(sessionID: sessionID)

        #expect(authority.sessionID == sessionID)
        #expect(authority.mode.isScratch)
        #expect(FileManager.default.fileExists(atPath: authority.rootDirectoryURL.path))

        let rootAttributes = try FileManager.default.attributesOfItem(atPath: authority.rootDirectoryURL.path)
        let rootPermissions = (rootAttributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((rootPermissions & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        let sandboxHomeURL = authority.rootDirectoryURL
            .appendingPathComponent(SandboxTokens.sandboxHomeSubfolderName, isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: sandboxHomeURL.path))

        let homeAttributes = try FileManager.default.attributesOfItem(atPath: sandboxHomeURL.path)
        let homePermissions = (homeAttributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((homePermissions & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)
    }

    @Test("AC-1: Promotes Scratch workspace to Project folder and copies non-hidden artifacts")
    func promoteScratchWorkspaceToProjectCopiesArtifacts() throws {
        let tempBaseURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        let targetProjectURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempBaseURL)
            try? FileManager.default.removeItem(at: targetProjectURL)
        }

        let provider = ScratchWorkspaceProvider(baseSupportDirectoryURL: tempBaseURL)
        let scratchAuthority = try provider.provisionScratchWorkspace()

        let artifactURL = scratchAuthority.rootDirectoryURL
            .appendingPathComponent(Self.sampleArtifactFileName, isDirectory: false)
        try Data(Self.sampleArtifactContent.utf8).write(to: artifactURL)

        let promotedAuthority = try provider.promoteScratchToProject(
            authority: scratchAuthority,
            targetProjectURL: targetProjectURL
        )

        #expect(!promotedAuthority.mode.isScratch)
        #expect(promotedAuthority.sessionID == scratchAuthority.sessionID)
        #expect(promotedAuthority.capabilities == .defaultProjectCapabilities)

        let copiedArtifactURL = promotedAuthority.rootDirectoryURL
            .appendingPathComponent(Self.sampleArtifactFileName, isDirectory: false)
        #expect(FileManager.default.fileExists(atPath: copiedArtifactURL.path))
        let copiedText = try String(contentsOf: copiedArtifactURL, encoding: .utf8)
        #expect(copiedText == Self.sampleArtifactContent)
    }

    @Test("AC-1 & AC-7: Bootstraps ~/.mcp-coop hidden profile hierarchy (config/projects, sandbox/scratch, sandbox/worktrees, sessions, logs) with 0o700 permissions")
    func bootstrapsHiddenUserProfileHierarchyWithOwnerOnlyPermissions() throws {
        let fakeHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: fakeHomeURL) }

        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: fakeHomeURL)

        let expectedDirectories: [URL] = [
            SandboxTokens.userProfileRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.configRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.projectsConfigRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.pluginsConfigRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.logsRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.sandboxRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.sandboxProfilesRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.scratchRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.worktreesRootURL(homeDirectoryURL: fakeHomeURL),
            SandboxTokens.sessionsRootURL(homeDirectoryURL: fakeHomeURL)
        ]

        #expect(
            SandboxTokens.userProfileRootURL(homeDirectoryURL: fakeHomeURL).lastPathComponent
                == SandboxTokens.userProfileRootFolderName
        )

        for directoryURL in expectedDirectories {
            #expect(FileManager.default.fileExists(atPath: directoryURL.path))
            let attributes = try FileManager.default.attributesOfItem(atPath: directoryURL.path)
            let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
            #expect((permissions & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)
        }
    }

    @Test("AC-1: Cleans up empty Scratch workspace and preserves non-empty Scratch workspace with user files")
    func cleansUpOnlyEmptyScratchWorkspaceAndPreservesUserFiles() throws {
        let tempBaseURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: tempBaseURL) }

        let provider = ScratchWorkspaceProvider(baseSupportDirectoryURL: tempBaseURL)

        // 1. Пустая Scratch-папка (содержит только пустой .sandbox-home) удаляется
        let emptyAuthority = try provider.provisionScratchWorkspace()
        #expect(FileManager.default.fileExists(atPath: emptyAuthority.rootDirectoryURL.path))
        let didCleanEmpty = provider.cleanupEmptyScratchDirectoryIfNeeded(for: emptyAuthority)
        #expect(didCleanEmpty)
        #expect(!FileManager.default.fileExists(atPath: emptyAuthority.rootDirectoryURL.path))

        // 2. Непустая Scratch-папка с пользовательским артефактом НЕ удаляется
        let nonEmptyAuthority = try provider.provisionScratchWorkspace()
        let userFileURL = nonEmptyAuthority.rootDirectoryURL
            .appendingPathComponent(Self.sampleArtifactFileName, isDirectory: false)
        try Data(Self.sampleArtifactContent.utf8).write(to: userFileURL)

        let didCleanNonEmpty = provider.cleanupEmptyScratchDirectoryIfNeeded(for: nonEmptyAuthority)
        #expect(!didCleanNonEmpty)
        #expect(FileManager.default.fileExists(atPath: userFileURL.path))
    }

    @Test("AC-1: ProjectConfigStore saves and reloads project passports in ~/.mcp-coop/config/projects/<id>.json")
    func projectConfigStoreSavesAndReloadsProjectPassports() throws {
        let tempProjectsConfigURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        let sampleProjectFolderURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirectoryPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempProjectsConfigURL)
            try? FileManager.default.removeItem(at: sampleProjectFolderURL)
        }

        let configStore = ProjectConfigStore(projectsRootURL: tempProjectsConfigURL)
        let projectID = UUID()
        let config = ProjectResourceConfig(
            id: projectID,
            rootDirectoryURL: sampleProjectFolderURL,
            capabilities: .defaultProjectCapabilities
        )

        try configStore.saveProjectConfig(config)
        let loaded = try configStore.loadProjectConfig(id: projectID)
        #expect(loaded == config)

        let allConfigs = try configStore.loadAllProjectConfigs()
        #expect(allConfigs == [config])
    }
}

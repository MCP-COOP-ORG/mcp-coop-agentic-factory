//
//  PathCanonicalizerTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты канонизации путей, блокировки обхода границы (../../), детекции симлинк-побегов и защиты .git/hooks, .git/config, .agents, .env* от записи (AC-2, AC-3 / CVE-2026-48124)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("PathCanonicalizer SDD Tests (AC-2, AC-3)")
struct PathCanonicalizerTests {
    private static let testWorkspacePrefix = "mcpcoop-boundary-tests-"
    private static let outsideSecretFileName = "outside-secret.txt"
    private static let outsideSecretContent = "secret"
    private static let escapeSymlinkName = "escape-link"
    private static let traversalRelativePath = "../../etc/passwd"
    private static let validSourceRelativePath = "Sources/App.swift"
    private static let gitHooksScriptRelativePath = ".git/hooks/pre-commit"
    private static let gitConfigRelativePath = ".git/config"
    private static let agentsRulesRelativePath = ".agents/rules/AGENTS.md"
    private static let dotenvLocalRelativePath = ".env.local"

    @Test("AC-2: Rejects lexical path traversal (../../) outside workspace boundary")
    func rejectsPathTraversalOutsideBoundary() throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()
        let traversalURL = workspaceURL.appendingPathComponent(Self.traversalRelativePath)

        #expect(throws: SandboxExecutionError.self) {
            _ = try canonicalizer.validatePath(traversalURL, intent: .read, authority: authority)
        }
    }

    @Test("AC-2: Detects and blocks symlink inside workspace resolving outside boundary")
    func blocksSymlinkEscapeOutsideWorkspace() throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        let outsideFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Self.outsideSecretFileName)-\(UUID().uuidString)")
        try Data(Self.outsideSecretContent.utf8).write(to: outsideFileURL)
        defer {
            try? FileManager.default.removeItem(at: workspaceURL)
            try? FileManager.default.removeItem(at: outsideFileURL)
        }

        let symlinkURL = workspaceURL.appendingPathComponent(Self.escapeSymlinkName)
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideFileURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()

        do {
            _ = try canonicalizer.validatePath(symlinkURL, intent: .read, authority: authority)
            Issue.record("Expected symlinkEscapeDetected error")
        } catch {
            if case .symlinkEscapeDetected = error {
                // Ожидаемое поведение AC-2
            } else {
                Issue.record("Unexpected error case: \(error)")
            }
        }
    }

    @Test("AC-3: Blocks write intent to .git/hooks, .git/config, .agents, and .env* while allowing read and normal source writes")
    func blocksProtectedPathMutationsAndAllowsRead() throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let canonicalizer = PathCanonicalizer()

        let protectedRelativePaths = [
            Self.gitHooksScriptRelativePath,
            Self.gitConfigRelativePath,
            Self.agentsRulesRelativePath,
            Self.dotenvLocalRelativePath
        ]

        for relativePath in protectedRelativePaths {
            let candidateURL = workspaceURL.appendingPathComponent(relativePath)
            do {
                _ = try canonicalizer.validatePath(candidateURL, intent: .write, authority: authority)
                Issue.record("Expected protectedPathMutationAttempt for \(relativePath)")
            } catch {
                #expect(error == .protectedPathMutationAttempt(relativePath: relativePath))
            }
        }

        // Чтение правил .agents/rules/AGENTS.md разрешено
        let agentsReadURL = workspaceURL.appendingPathComponent(Self.agentsRulesRelativePath)
        let resolvedReadURL = try canonicalizer.validatePath(agentsReadURL, intent: .read, authority: authority)
        #expect(resolvedReadURL.path.hasSuffix(Self.agentsRulesRelativePath))

        // Запись в обычный исходный файл Sources/App.swift разрешена
        let validSourceURL = workspaceURL.appendingPathComponent(Self.validSourceRelativePath)
        let resolvedWriteURL = try canonicalizer.validatePath(validSourceURL, intent: .write, authority: authority)
        #expect(resolvedWriteURL.path.hasSuffix(Self.validSourceRelativePath))
    }
}

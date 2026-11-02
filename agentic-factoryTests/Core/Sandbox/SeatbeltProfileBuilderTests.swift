//
//  SeatbeltProfileBuilderTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты генератора профилей macOS Seatbelt: проверка (deny default), (deny network*), экранирования кавычек и запрета записи в .git/hooks, .git/config, .agents, .env (AC-3, AC-5 / CVE-2026-48124)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SeatbeltProfileBuilder SDD Tests (AC-3, AC-5)")
struct SeatbeltProfileBuilderTests {
    private static let sampleWorkspacePath = "/Users/developer/Projects/My \"Quoted\" Repo"
    private static let sampleTempPath = "/tmp/mcp-coop-session-test"
    private static let expectedDenyDefault = "(deny default)"
    private static let expectedImportBsd = "(import \"bsd.sb\")"
    private static let expectedDenyNetwork = "(deny network*)"
    private static let expectedAllowMapExecutable = "(allow file-map-executable)"
    private static let expectedEscapedQuoteFragment = "My \\\"Quoted\\\" Repo"
    private static let expectedDenyGitHooks = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.git/hooks\"))"
    private static let expectedDenyGitConfig = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.git/config\"))"
    private static let expectedDenyAgents = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.agents\"))"
    private static let expectedDenyDotenv = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.env\"))"

    @Test("AC-3 & AC-5: Generates deny-default offline Seatbelt profile with escaped paths and explicit protected subpath write denials")
    func buildsStrictOfflineSeatbeltProfileWithProtectedWriteLocks() {
        let workspaceURL = URL(fileURLWithPath: Self.sampleWorkspacePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Self.sampleTempPath, isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        let builder = SeatbeltProfileBuilder()
        let profile = builder.buildProfile(for: authority, sessionTempDirectoryURL: tempURL)

        #expect(profile.contains(Self.expectedDenyDefault))
        #expect(profile.contains(Self.expectedImportBsd))
        #expect(profile.contains(Self.expectedDenyNetwork))
        #expect(profile.contains(Self.expectedAllowMapExecutable))
        #expect(profile.contains(Self.expectedEscapedQuoteFragment))
        #expect(profile.contains(Self.expectedDenyGitHooks))
        #expect(profile.contains(Self.expectedDenyGitConfig))
        #expect(profile.contains(Self.expectedDenyAgents))
        #expect(profile.contains(Self.expectedDenyDotenv))
    }
}

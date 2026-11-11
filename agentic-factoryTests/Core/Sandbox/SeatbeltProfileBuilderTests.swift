//
//  SeatbeltProfileBuilderTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты генератора профилей macOS Seatbelt: проверка (deny default), (deny network*), экранирования кавычек, запрета записи в .git/hooks, .git/config, .agents, .env, белого списка Mach-сервисов и универсальной блокировки секретов хоста (AC-3, AC-5, AC-11, AC-12 / CVE-2026-48124 / OWASP ASI05)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SeatbeltProfileBuilder SDD Tests (AC-3, AC-5, AC-11, AC-12)")
struct SeatbeltProfileBuilderTests {
    private static let sampleWorkspacePath = "/Users/developer/Projects/My \"Quoted\" Repo"
    private static let sampleHomePath = "/Users/developer"
    private static let sampleTempPath = "/tmp/mcp-coop-session-test"
    private static let expectedDenyDefault = "(deny default)"
    private static let expectedImportBsd = "(import \"bsd.sb\")"
    private static let expectedDenyNetwork = "(deny network*)"
    private static let expectedAllowMapExecutable = "(allow file-map-executable)"
    private static let forbiddenGlobalAllowMachLookup = "(allow mach-lookup)"
    private static let expectedAllowMachLookupGlobalPrefix = "(allow mach-lookup (global-name \""
    private static let expectedDenyMachLookupGlobalPrefix = "(deny mach-lookup (global-name \""
    private static let expectedPasteboardMachService = "com.apple.pasteboard.1"
    private static let expectedLaunchServicesMachService = "com.apple.coreservices.launchservicesd"
    private static let expectedEscapedQuoteFragment = "My \\\"Quoted\\\" Repo"
    private static let expectedDenyGitHooks = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.git/hooks\"))"
    private static let expectedDenyGitConfig = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.git/config\"))"
    private static let expectedDenyAgents = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.agents\"))"
    private static let expectedDenyDotenv = "(deny file-write* (subpath \"/Users/developer/Projects/My \\\"Quoted\\\" Repo/.env\"))"

    @Test("AC-3 & AC-5: Generates deny-default offline Seatbelt profile with escaped paths and explicit protected subpath write denials")
    func buildsStrictOfflineSeatbeltProfileWithProtectedWriteLocks() {
        let workspaceURL = URL(fileURLWithPath: Self.sampleWorkspacePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Self.sampleTempPath, isDirectory: true)
        let homeURL = URL(fileURLWithPath: Self.sampleHomePath, isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        let builder = SeatbeltProfileBuilder()
        let profile = builder.buildProfile(
            for: authority,
            sessionTempDirectoryURL: tempURL,
            homeDirectoryURL: homeURL
        )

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

    @Test("AC-11: Replaces blanket (allow mach-lookup) with curated global-name allowlist and explicit high-risk XPC service denials")
    func enforcesCuratedMachLookupAllowlistAndExplicitDenials() {
        let workspaceURL = URL(fileURLWithPath: Self.sampleWorkspacePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Self.sampleTempPath, isDirectory: true)
        let homeURL = URL(fileURLWithPath: Self.sampleHomePath, isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        let builder = SeatbeltProfileBuilder()
        for policy in [
            SandboxExecutionPolicyKind.standardCommand,
            SandboxExecutionPolicyKind.mcpStdioServer()
        ] {
            let profile = builder.buildProfile(
                for: authority,
                sessionTempDirectoryURL: tempURL,
                policy: policy,
                homeDirectoryURL: homeURL
            )

            #expect(!profile.contains(Self.forbiddenGlobalAllowMachLookup))
            #expect(profile.contains(Self.expectedAllowMachLookupGlobalPrefix))
            #expect(profile.contains(Self.expectedDenyMachLookupGlobalPrefix))
            #expect(profile.contains(Self.expectedPasteboardMachService))
            #expect(profile.contains(Self.expectedLaunchServicesMachService))

            for allowedService in SandboxTokens.seatbeltAllowedMachServiceNames {
                #expect(profile.contains("(global-name \"\(allowedService)\")"))
            }
            for deniedService in SandboxTokens.seatbeltDeniedMachServiceNames {
                #expect(profile.contains("(global-name \"\(deniedService)\")"))
            }
        }
    }

    @Test("AC-12: Denies all 8 host credential home subpaths across standardCommand and mcpStdioServer even when workspaceRoot equals fakeHome")
    func deniesAllHostCredentialHomeSubpathsAcrossAllPoliciesIncludingHomeWorkspace() throws {
        let fakeHomeURL = URL(fileURLWithPath: Self.sampleHomePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Self.sampleTempPath, isDirectory: true)
        // Проверяем крайний случай: пользователь по ошибке выбрал домашнюю директорию как корень проекта (workspaceRoot == fakeHome)
        let homeWorkspaceAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: fakeHomeURL.path),
            rootDirectoryURL: fakeHomeURL
        )

        let builder = SeatbeltProfileBuilder()
        let resolvedHomePath = SeatbeltProfileBuilder.resolveKernelPath(fakeHomeURL.path)
        let expectedWorkspaceAllowRead = "(allow file-read* (subpath \"\(SeatbeltProfileBuilder.escapePath(resolvedHomePath))\"))"

        #expect(ProtectedPathPolicy.hostCredentialHomeSubpaths.count == 8)

        for policy in [
            SandboxExecutionPolicyKind.standardCommand,
            SandboxExecutionPolicyKind.mcpStdioServer(
                allowedRoots: [fakeHomeURL],
                workspaceReadOnly: false,
                allowedOutboundHostnames: []
            )
        ] {
            let profile = builder.buildProfile(
                for: homeWorkspaceAuthority,
                sessionTempDirectoryURL: tempURL,
                policy: policy,
                homeDirectoryURL: fakeHomeURL
            )

            let allowReadRange = try #require(profile.range(of: expectedWorkspaceAllowRead))

            for credentialSubpath in ProtectedPathPolicy.hostCredentialHomeSubpaths {
                let resolvedCredentialPath = SeatbeltProfileBuilder.resolveKernelPath(
                    "\(resolvedHomePath)/\(credentialSubpath)"
                )
                let expectedDenyRule = "(deny file-read* file-write* (subpath \"\(SeatbeltProfileBuilder.escapePath(resolvedCredentialPath))\"))"
                let denyRange = try #require(profile.range(of: expectedDenyRule))
                // В SBPL более позднее правило переопределяет более раннее: запрет секретов обязан идти после allow на корень
                #expect(denyRange.lowerBound > allowReadRange.lowerBound)
            }
        }
    }
}

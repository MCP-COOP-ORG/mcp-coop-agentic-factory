//
//  CleanEnvironmentBuilderTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты стерильного окружения дочерних процессов (Clean ENV): отсутствие утечки секретов хоста и блокировка инжекции секретных ключей (AC-6)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("CleanEnvironmentBuilder SDD Tests (AC-6)")
struct CleanEnvironmentBuilderTests {
    private static let workspacePath = "/tmp/mcpcoop-clean-env-workspace"
    private static let tempPath = "/tmp/mcpcoop-clean-env-tmp"
    private static let forbiddenAnthropicKey = "ANTHROPIC_API_KEY"
    private static let forbiddenGithubToken = "GITHUB_TOKEN"
    private static let forbiddenSSHAuthSock = "SSH_AUTH_SOCK"
    private static let forbiddenAWSSecret = "AWS_SECRET_ACCESS_KEY"
    private static let allowedCustomFlagKey = "MCP_COOP_FEATURE_FLAG"
    private static let allowedCustomFlagValue = "enabled"
    private static let maliciousHomeOverride = "/Users/attacker"

    @Test("AC-6: Builds sterile environment, strips secret keys, and blocks overriding HOME/PATH")
    func buildsSterileEnvironmentWithoutSecrets() {
        let workspaceURL = URL(fileURLWithPath: Self.workspacePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Self.tempPath, isDirectory: true)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceURL
        )

        let builder = CleanEnvironmentBuilder()
        let env = builder.buildEnvironment(
            for: authority,
            actorTag: .subAgent(index: 2),
            sessionTempDirectoryURL: tempURL,
            additionalEnvironment: [
                Self.forbiddenAnthropicKey: "sk-secret",
                Self.forbiddenGithubToken: "ghp_secret",
                Self.forbiddenSSHAuthSock: "/private/tmp/com.apple.launchd/Listeners",
                Self.forbiddenAWSSecret: "aws-secret",
                SandboxTokens.envKeyHome: Self.maliciousHomeOverride,
                Self.allowedCustomFlagKey: Self.allowedCustomFlagValue
            ]
        )

        // Секреты хоста и запрещённые подстроки отфильтрованы
        #expect(env[Self.forbiddenAnthropicKey] == nil)
        #expect(env[Self.forbiddenGithubToken] == nil)
        #expect(env[Self.forbiddenSSHAuthSock] == nil)
        #expect(env[Self.forbiddenAWSSecret] == nil)

        // Системный ключ HOME не может быть переопределён через additionalEnvironment
        let expectedSandboxHome = "\(authority.rootDirectoryPath)/\(SandboxTokens.sandboxHomeSubfolderName)"
        #expect(env[SandboxTokens.envKeyHome] == expectedSandboxHome)
        #expect(env[SandboxTokens.envKeyWorkspaceRoot] == authority.rootDirectoryPath)
        #expect(env[SandboxTokens.envKeyAgentTag] == AgentActorTag.subAgent(index: 2).code)
        #expect(env[SandboxTokens.envKeySessionID] == sessionID.uuidString)
        #expect(env[SandboxTokens.envKeyIsScratch] == SandboxTokens.booleanTrueLiteral)

        // Безопасные пользовательские флаги проходят фильтр
        #expect(env[Self.allowedCustomFlagKey] == Self.allowedCustomFlagValue)
    }
}

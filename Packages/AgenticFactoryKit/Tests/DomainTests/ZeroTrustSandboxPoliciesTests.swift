// ABOUTME: DomainTests/ZeroTrustSandboxPoliciesTests.swift
// ROLE: Модульные тесты 3 режимов прав (compat decode autoApprove), квот ресурсов, политик проекта и контрактов песочницы.
// BOUNDARIES: Запрещены системные вызовы Keychain/POSIX, UI-фреймворки и тесты соседних таргетов.
// CONTEXT: Тестовый сьют DomainTests пакета AgenticFactoryKit.

import Domain
import Foundation
import Testing

@Suite("Zero-Trust Sandbox v2 Domain Policies")
struct ZeroTrustSandboxPoliciesTests {
    @Test
    func `AgentLocalPermissionMode содержит ровно 3 режима и декодирует устаревший autoApprove в defaultMode`() throws {
        #expect(AgentLocalPermissionMode.allCases == [.requestReview, .defaultMode, .turbo])

        let legacyJSON = Data("\"autoApprove\"".utf8)
        let decodedLegacy = try JSONDecoder().decode(AgentLocalPermissionMode.self, from: legacyJSON)
        #expect(decodedLegacy == .defaultMode)

        let turboJSON = Data("\"turbo\"".utf8)
        let decodedTurbo = try JSONDecoder().decode(AgentLocalPermissionMode.self, from: turboJSON)
        #expect(decodedTurbo == .turbo)

        let invalidJSON = Data("\"unknownMode\"".utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(AgentLocalPermissionMode.self, from: invalidJSON)
        }
    }

    @Test
    func `SandboxResourceQuota clamped ограничивает значения в допустимых границах SSOT`() throws {
        let tooLow = SandboxResourceQuota(
            maxCPUCount: 0,
            maxMemoryMB: 16,
            commandTimeoutSeconds: 1,
            maxOutputBytes: 128,
            maxConcurrentSandboxes: 0
        ).clamped()

        #expect(tooLow.maxCPUCount == SandboxSecurityTokens.minCPUCount)
        #expect(tooLow.maxMemoryMB == SandboxSecurityTokens.minMemoryMB)
        #expect(tooLow.commandTimeoutSeconds == SandboxSecurityTokens.minTimeoutSeconds)
        #expect(tooLow.maxOutputBytes == SandboxSecurityTokens.minOutputBytes)
        #expect(tooLow.maxConcurrentSandboxes == SandboxSecurityTokens.minConcurrentSandboxes)

        let tooHigh = SandboxResourceQuota(
            maxCPUCount: 64,
            maxMemoryMB: 65536,
            commandTimeoutSeconds: 9999,
            maxOutputBytes: 99_999_999,
            maxConcurrentSandboxes: 32
        ).clamped()

        #expect(tooHigh.maxCPUCount == SandboxSecurityTokens.maxCPUCountLimit)
        #expect(tooHigh.maxMemoryMB == SandboxSecurityTokens.maxMemoryMBLimit)
        #expect(tooHigh.commandTimeoutSeconds == SandboxSecurityTokens.maxTimeoutSecondsLimit)
        #expect(tooHigh.maxOutputBytes == SandboxSecurityTokens.maxOutputBytesLimit)
        #expect(tooHigh.maxConcurrentSandboxes == SandboxSecurityTokens.maxConcurrentSandboxesLimit)

        let emptyJSON = Data("{}".utf8)
        let decodedDefault = try JSONDecoder().decode(SandboxResourceQuota.self, from: emptyJSON)
        #expect(decodedDefault == .defaultValue)
    }

    @Test
    func `ProjectSecurityPolicy и ProjectResourceConfig обратно-совместимы с legacy JSON`() throws {
        let legacyPolicyJSON = Data("{}".utf8)
        let decodedPolicy = try JSONDecoder().decode(ProjectSecurityPolicy.self, from: legacyPolicyJSON)
        #expect(decodedPolicy.allowedEgressDomains.isEmpty)
        #expect(decodedPolicy.browserAllowedDomains.isEmpty)
        #expect(decodedPolicy.browserBlockedDomains.isEmpty)
        #expect(decodedPolicy.browserDownloadPolicy == .denyAll)

        var legacyProject = ProjectResourceConfig(
            rootDirectoryURL: URL(fileURLWithPath: "/tmp/legacy-project", isDirectory: true),
            isTrusted: true,
            allowedNetworkDomains: ["api.github.com", "API.GITHUB.COM."]
        )
        #expect(legacyProject.allowedNetworkDomains == legacyProject.projectSecurityPolicy.allowedEgressDomains)
        legacyProject.allowedNetworkDomains = ["registry.npmjs.org", "REGISTRY.NPMJS.ORG."]
        #expect(legacyProject.projectSecurityPolicy.allowedEgressDomains == ["registry.npmjs.org"])
        #expect(legacyProject.allowedNetworkDomains == ["registry.npmjs.org"])

        let encoded = try JSONEncoder().encode(legacyProject)
        var rawObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(rawObject["allowedNetworkDomains"] == nil)
        rawObject.removeValue(forKey: "projectSecurityPolicy")
        rawObject["allowedNetworkDomains"] = ["api.github.com", "API.GITHUB.COM."]
        let legacyData = try JSONSerialization.data(withJSONObject: rawObject)

        let decodedProject = try JSONDecoder().decode(ProjectResourceConfig.self, from: legacyData)
        #expect(decodedProject.allowedNetworkDomains == ["api.github.com"])
        #expect(decodedProject.projectSecurityPolicy.allowedEgressDomains == ["api.github.com"])
        #expect(decodedProject.projectSecurityPolicy.browserDownloadPolicy == .quarantineWithApproval)
    }

    @Test
    func `OCIImageStatusSnapshot, ZeroSecretServiceBinding и SandboxExecutionResult проверяют инварианты`() throws {
        #expect(!OCIImageStatusSnapshot.notInstalled.isReady)
        #expect(OCIImageStatusSnapshot.pulling(progress: 0.5).isBusy)
        #expect(OCIImageStatusSnapshot.ready(reference: "alpine:3.20", digest: "sha256:abc", totalBytes: 1024).isReady)

        let binding = ZeroSecretServiceBinding(
            serviceID: "github",
            displayName: "GitHub API",
            targetBaseURL: "https://api.github.com",
            allowedHost: "API.GITHUB.COM.",
            placeholderEnvVar: "GITHUB_TOKEN",
            keychainAccount: "mcp.coop.github"
        )
        #expect(binding.isValidHTTPS)
        #expect(binding.allowedHost == "api.github.com")

        let legacyResultJSON = Data(
            #"{"exitCode":0,"stdout":"","stderr":"","durationMilliseconds":15,"wasTimedOut":false}"#.utf8
        )
        let decodedResult = try JSONDecoder().decode(SandboxExecutionResult.self, from: legacyResultJSON)
        #expect(!decodedResult.wasOutputTruncated)
    }
}

// ABOUTME: EngineSandboxTests/EgressPolicyCoordinatorTests.swift
// ROLE: Юнит-тесты координатора EgressPolicyCoordinator: allowlist проекта, кэш правил, эскалация и www-компаньон.
// BOUNDARIES: Тестирует исключительно EgressPolicyCoordinator и SandboxEgressProxyService во временном каталоге.
// CONTEXT: Верифицирует извлечённую бизнес-логику авторизации исходящих доменов в EngineSandbox.

import CommonFoundation
@testable import Domain
@testable import EngineSandbox
import Foundation
import Testing

@Suite("EgressPolicyCoordinator")
struct EgressPolicyCoordinatorTests {
    @Test
    func `wwwCompanionDomain and project allowlist matching handle apex, www, and wildcard domains`() {
        #expect(EgressPolicyCoordinator.wwwCompanionDomain(for: "example.com") == "www.example.com")
        #expect(EgressPolicyCoordinator.wwwCompanionDomain(for: "www.example.com") == "example.com")
        #expect(EgressPolicyCoordinator.wwwCompanionDomain(for: "localhost") == nil)

        let project = ProjectResourceConfig(
            name: "Demo",
            rootDirectoryURL: URL(fileURLWithPath: "/tmp/demo", isDirectory: true),
            allowedNetworkDomains: ["api.github.com", "*.openai.com"]
        )
        #expect(EgressPolicyCoordinator.isDomainAllowed("api.github.com", by: project))
        #expect(EgressPolicyCoordinator.isDomainAllowed("chat.openai.com", by: project))
        #expect(!EgressPolicyCoordinator.isDomainAllowed("openai.com", by: project))
        #expect(!EgressPolicyCoordinator.isDomainAllowed("evil.com", by: project))
    }

    @Test
    func `authorizeEgressDomain allows project allowlist without escalation and handles allowForProject escalation`(
    ) async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EgressPolicyCoordinator-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let projectStore = ProjectConfigStore(projectsRootURL: tempDir)
        let project = ProjectResourceConfig(
            name: "TestProject",
            rootDirectoryURL: tempDir,
            allowedNetworkDomains: ["docs.swift.org"]
        )
        try projectStore.saveProjectConfig(project)

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: tempDir.path),
            rootDirectoryURL: tempDir
        )
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Test",
            authority: authority,
            projectID: project.id
        )
        let proxy = SandboxEgressProxyService()
        let recorded = MutexBox<(escalations: Int, persisted: [String], resolutions: [AgentEscalationResolution])>((
            0,
            [],
            []
        ))

        let coordinator = EgressPolicyCoordinator(
            egressProxyService: proxy,
            projectConfigStore: projectStore,
            hooks: EgressPolicyHooks(
                resolveManifest: { _ in manifest },
                recordDomainResolution: { resolution, _, _, _ in
                    recorded.withLock { $0.resolutions.append(resolution) }
                },
                resolveEscalation: { _ in
                    recorded.withLock { $0.escalations += 1 }
                    return .allowForProject
                },
                persistAllowedDomain: { domain, _, _ in
                    recorded.withLock { $0.persisted.append(domain) }
                }
            )
        )

        #expect(await !coordinator.authorizeEgressDomain("", port: 443, sessionID: sessionID))
        #expect(await !coordinator.authorizeEgressDomain("docs.swift.org", port: 0, sessionID: sessionID))
        #expect(await coordinator.authorizeEgressDomain("docs.swift.org", port: 443, sessionID: sessionID))
        #expect(recorded.read { $0.escalations } == 0)

        #expect(await coordinator.authorizeEgressDomain("api.anthropic.com", port: 443, sessionID: sessionID))
        let snapshot = recorded.read { $0 }
        #expect(snapshot.escalations == 1)
        #expect(snapshot.persisted == ["api.anthropic.com"])
        #expect(snapshot.resolutions == [.allowForProject])
    }

    @Test
    func `authorizeEgressDomain respects deny escalation and cached deny rules`() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EgressPolicyDeny-\(UUID().uuidString)", isDirectory: true)
        let projectStore = ProjectConfigStore(projectsRootURL: tempDir)
        let proxy = SandboxEgressProxyService()
        let sessionID = UUID()
        let cached = MutexBox<[String: AgentEscalationResolution]>([:])
        let escalationCalls = MutexBox(0)

        let coordinator = EgressPolicyCoordinator(
            egressProxyService: proxy,
            projectConfigStore: projectStore,
            hooks: EgressPolicyHooks(
                cachedDomainResolution: { domain, _, targetSessionID in
                    cached.read { $0["\(targetSessionID?.uuidString ?? "global")::\(domain)"] }
                },
                recordDomainResolution: { resolution, domain, _, targetSessionID in
                    cached.withLock {
                        $0["\(targetSessionID?.uuidString ?? "global")::\(domain)"] = resolution
                    }
                },
                resolveEscalation: { _ in
                    escalationCalls.withLock { $0 += 1 }
                    return .deny
                }
            )
        )

        #expect(await !coordinator.authorizeEgressDomain("blocked.example.com", port: 443, sessionID: sessionID))
        #expect(escalationCalls.read { $0 } == 1)
        #expect(await !coordinator.authorizeEgressDomain("blocked.example.com", port: 443, sessionID: sessionID))
        #expect(escalationCalls.read { $0 } == 1)
    }

    @Test
    func `approveOnce permits one request without persisting into session proxy or rule cache`() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EgressPolicyOnce-\(UUID().uuidString)", isDirectory: true)
        let projectStore = ProjectConfigStore(projectsRootURL: tempDir)
        let proxy = SandboxEgressProxyService()
        let sessionID = UUID()
        let cached = MutexBox<[String: AgentEscalationResolution]>([:])
        let escalationCalls = MutexBox(0)

        let coordinator = EgressPolicyCoordinator(
            egressProxyService: proxy,
            projectConfigStore: projectStore,
            hooks: EgressPolicyHooks(
                cachedDomainResolution: { domain, _, targetSessionID in
                    cached.read { $0["\(targetSessionID?.uuidString ?? "global")::\(domain)"] }
                },
                recordDomainResolution: { resolution, domain, _, targetSessionID in
                    cached.withLock {
                        $0["\(targetSessionID?.uuidString ?? "global")::\(domain)"] = resolution
                    }
                },
                resolveEscalation: { _ in
                    escalationCalls.withLock { $0 += 1 }
                    return .approveOnce
                }
            )
        )

        #expect(await coordinator.authorizeEgressDomain("once.example.com", port: 443, sessionID: sessionID))
        #expect(await coordinator.allowedSessionDomainsCountForTest(proxy: proxy, sessionID: sessionID) == 0)
        #expect(cached.read { $0.isEmpty })
        #expect(await coordinator.authorizeEgressDomain("once.example.com", port: 443, sessionID: sessionID))
        #expect(escalationCalls.read { $0 } == 2)
    }
}

private extension EgressPolicyCoordinator {
    func allowedSessionDomainsCountForTest(proxy: SandboxEgressProxyService, sessionID: UUID) async -> Int {
        await proxy.allowedSessionDomains(for: sessionID).count
    }
}

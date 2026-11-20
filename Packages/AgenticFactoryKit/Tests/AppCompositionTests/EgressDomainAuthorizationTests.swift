// ABOUTME: AppCompositionTests/EgressDomainAuthorizationTests.swift
// ROLE: Тесты политики авторизации доменов SandboxEgressProxyService через RuntimeServiceGraph и RuntimeEscalationBridge.
// BOUNDARIES: Работает строго во временной песочнице без ~/.mcp-coop, системного Keychain и внешних сетевых вызовов.
// CONTEXT: Проверяет авто-разрешение из allowlist проекта, эскалацию .approveOnce/.deny/.allowForProject и кэширование www-компаньона.

@testable import AppComposition
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("Egress Proxy Domain Authorization")
@MainActor
struct EgressDomainAuthorizationTests {
    private func makeGraphWithActiveProject(
        allowedDomains: [String] = []
    ) async throws -> (graph: RuntimeServiceGraph, projectID: UUID, cleanup: () -> Void) {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-egress-tests-\(uniqueID)", isDirectory: true)
        let workspaceURL = rootURL.appendingPathComponent("workspace", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)

        let suiteName = "ai.mcpcoop.tests.egress.\(uniqueID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let keychain = PipelineTestKeychainVault()

        let graph = RuntimeServiceGraph(
            profileRootURL: rootURL,
            userDefaults: defaults,
            llmKeychainStore: keychain,
            mcpKeychainStore: keychain,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )

        var project = ProjectResourceConfig(
            name: "Egress Test Project",
            rootDirectoryURL: workspaceURL,
            allowedNetworkDomains: allowedDomains
        )
        try graph.projectConfigStore.saveProjectConfig(project)
        project = try #require(try graph.projectConfigStore.loadProjectConfig(id: project.id))

        let manifest = AgentSessionManifest(
            sessionID: UUID(),
            title: "Egress Session",
            authority: WorkspaceAuthority(
                mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
                rootDirectoryURL: workspaceURL,
                isWorkspaceTrusted: true
            ),
            projectID: project.id
        )
        try await graph.sessionEventStore.saveManifest(manifest)
        _ = await graph.activateSessionInKernel(manifest)

        let cleanup: () -> Void = {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: rootURL)
        }
        return (graph, project.id, cleanup)
    }

    @Test("Домен из allowlist проекта одобряется автоматически без вызова эскалации")
    func projectAllowlistDomainApprovedWithoutEscalation() async throws {
        let (graph, _, cleanup) = try await makeGraphWithActiveProject(allowedDomains: ["swift.org"])
        defer { cleanup() }

        var escalationCount = 0
        graph.escalationBridge.onCommandEscalation = { _ in
            escalationCount += 1
            return .deny
        }

        let allowed = await graph.authorizeEgressDomain("swift.org", port: 443)
        #expect(allowed)
        #expect(escalationCount == 0)

        let sessionDomains = await graph.egressProxyService.allowedSessionDomains()
        #expect(sessionDomains.contains("swift.org"))
        #expect(sessionDomains.contains("www.swift.org"))
    }

    @Test("Неизвестный домен запрашивает эскалацию: approveOnce открывает сессию, deny блокирует без повторов")
    func unknownDomainEscalatesAndRespectsApproveOnceAndDeny() async throws {
        let (graph, _, cleanup) = try await makeGraphWithActiveProject()
        defer { cleanup() }

        var requestedKinds: [MCPUserEscalationKind] = []
        graph.escalationBridge.onCommandEscalation = { request in
            requestedKinds.append(request.kind)
            if case let .networkDomainConfirmation(domain, _) = request.kind, domain == "swift.org" {
                return .approveOnce
            }
            return .deny
        }

        let swiftAllowed = await graph.authorizeEgressDomain("swift.org", port: 443)
        #expect(swiftAllowed)
        #expect(requestedKinds == [.networkDomainConfirmation(domain: "swift.org", port: 443)])

        let swiftSecondCheck = await graph.authorizeEgressDomain("swift.org", port: 443)
        #expect(swiftSecondCheck)
        #expect(requestedKinds.count == 1)

        let blockedFirst = await graph.authorizeEgressDomain("blocked.example", port: 443)
        #expect(!blockedFirst)
        #expect(requestedKinds.count == 2)

        let blockedSecond = await graph.authorizeEgressDomain("blocked.example", port: 443)
        #expect(!blockedSecond)
        #expect(requestedKinds.count == 2)
    }

    @Test("allowForProject сохраняет домен в allowedNetworkDomains паспорта проекта")
    func allowForProjectPersistsDomainToProjectConfig() async throws {
        let (graph, projectID, cleanup) = try await makeGraphWithActiveProject()
        defer { cleanup() }

        graph.escalationBridge.onCommandEscalation = { _ in .allowForProject }

        let allowed = await graph.authorizeEgressDomain("developer.apple.com", port: 443)
        #expect(allowed)

        let reloaded = try #require(try graph.projectConfigStore.loadProjectConfig(id: projectID))
        #expect(reloaded.allowedNetworkDomains.contains("developer.apple.com"))
    }
}

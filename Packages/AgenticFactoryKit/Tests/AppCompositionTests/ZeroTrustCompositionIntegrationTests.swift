// ABOUTME: AppCompositionTests/ZeroTrustCompositionIntegrationTests.swift
// ROLE: Интеграционные тесты склейки Zero-Trust Sandbox v2 в AppComposition (SettingsPort, DiagnosticsPort, EventStreamBinder, ContourBadge).
// BOUNDARIES: Изолированные временные каталоги профиля и UserDefaults(suiteName:); без реального Keychain и сети.
// CONTEXT: Тестовый таргет AppCompositionTests пакета AgenticFactoryKit.

@testable import AppComposition
import Domain
import EngineSandbox
import Foundation
import PresentationState
import Testing

@Suite("Zero-Trust Sandbox v2 AppComposition Integration")
struct ZeroTrustCompositionIntegrationTests {
    @Test
    @MainActor
    func `SettingsActionPort and DiagnosticsActionPort persist quotas, browser policy, and load security audit events`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-zt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let services = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        #expect(services.turnOrchestrator.tierRouter != nil)
        let coordinator = WorkbenchCoordinatorBox()
        let settingsPort = LiveProjectsAndSettingsPorts.makeSettingsPort(services: services, coordinator: coordinator)
        let diagnosticsPort = LiveOrchestrationAndInspectorPorts.makeDiagnosticsPort(
            services: services,
            coordinator: coordinator
        )

        let customQuota = SandboxResourceQuota(
            maxCPUCount: 4,
            maxMemoryMB: 2048,
            commandTimeoutSeconds: 90,
            maxOutputBytes: 131_072,
            maxConcurrentSandboxes: 3
        )
        try await settingsPort.saveSandboxResourceQuota(customQuota)

        let customPolicy = ProjectSecurityPolicy(
            allowedEgressDomains: ["api.github.com"],
            browserAllowedDomains: ["docs.swift.org"],
            browserBlockedDomains: ["evil.example.com"],
            browserDownloadPolicy: .denyAll
        )
        try await settingsPort.saveProjectSecurityPolicy(customPolicy)

        let loadedSettings = try await settingsPort.loadSettings()
        #expect(loadedSettings.sandboxResourceQuota == customQuota)
        #expect(loadedSettings.projectSecurityPolicy == customPolicy)

        try await settingsPort.revokeEgressDomain("api.github.com")
        let afterRevoke = try await settingsPort.loadSettings()
        #expect(afterRevoke.projectSecurityPolicy.allowedEgressDomains.isEmpty)

        let sessionID = UUID()
        await services.auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionID,
                kind: .ssrfBlocked,
                summary: "Blocked loopback SSRF attempt",
                target: "127.0.0.1"
            )
        )
        let unscopedAuditEvents = try await diagnosticsPort.loadSecurityAuditEvents(nil)
        #expect(unscopedAuditEvents.isEmpty)

        let auditEvents = try await diagnosticsPort.loadSecurityAuditEvents(sessionID)
        #expect(auditEvents.contains { $0.kind == .ssrfBlocked })
    }

    @Test
    @MainActor
    func `RuntimeEventStreamBinder forwards SecurityAuditEvent to DiagnosticsStore and ChatSessionStore`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-binder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.binder.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let services = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        let workbench = WorkbenchStateContainer.makePreviewMock()
        let activeSessionID = try #require(workbench.projects.selectedSessionID)
        let binder = RuntimeEventStreamBinder(services: services, workbench: workbench)
        binder.start()
        defer { binder.stop() }

        // Событие без sessionID не должно попадать в активную сессию.
        await services.auditLogger.record(
            SecurityAuditEvent(
                sessionID: nil,
                kind: .egressDomainBlocked,
                summary: "Unscoped host event",
                target: "denied.example.test"
            )
        )
        await services.auditLogger.record(
            SecurityAuditEvent(
                sessionID: activeSessionID,
                kind: .dlpSecretRedacted,
                summary: "Redacted token in test",
                target: "run_command.stdout"
            )
        )

        for _ in 0 ..< 40 {
            if workbench.diagnostics.securityAuditEvents.contains(where: { $0.kind == .dlpSecretRedacted }) {
                break
            }
            try await Task.sleep(for: .milliseconds(25))
        }

        #expect(workbench.diagnostics.securityAuditEvents.contains { $0.kind == .dlpSecretRedacted })
        #expect(!workbench.diagnostics.securityAuditEvents.contains { $0.sessionID == nil })
    }

    @Test
    @MainActor
    func `clearSecurityAuditEvents persists securityAuditClearedAt watermark without deleting append-only ledger`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-audit-watermark-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.audit.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let services = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        let diagnosticsPort = LiveOrchestrationAndInspectorPorts.makeDiagnosticsPort(
            services: services,
            coordinator: WorkbenchCoordinatorBox()
        )
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )
        try await services.sessionEventStore.saveManifest(AgentSessionManifest(
            sessionID: sessionID,
            title: "Audit",
            authority: authority
        ))

        let olderEvent = SecurityAuditEvent(
            timestamp: Date.distantPast,
            sessionID: sessionID,
            kind: .ssrfBlocked,
            summary: "Old SSRF",
            target: "169.254.169.254"
        )
        await services.auditLogger.record(olderEvent)
        #expect(try await diagnosticsPort.loadSecurityAuditEvents(sessionID).contains { $0.id == olderEvent.id })

        try await diagnosticsPort.clearSecurityAuditEvents(sessionID)

        let newerEvent = SecurityAuditEvent(
            timestamp: Date.distantFuture,
            sessionID: sessionID,
            kind: .egressDomainBlocked,
            summary: "New Egress",
            target: "evil.example"
        )
        await services.auditLogger.record(newerEvent)

        let loadedEvents = try await diagnosticsPort.loadSecurityAuditEvents(sessionID)
        let diagnosticsSnapshot = try await diagnosticsPort.loadDiagnostics(sessionID)
        #expect(!loadedEvents.contains { $0.id == olderEvent.id })
        #expect(loadedEvents.contains { $0.id == newerEvent.id })
        #expect(!diagnosticsSnapshot.securityAuditEvents.contains { $0.id == olderEvent.id })
        #expect(diagnosticsSnapshot.securityAuditEvents.contains { $0.id == newerEvent.id })
        let persistedEvents = await services.auditLogger.loadRecentEvents()
        #expect(persistedEvents.contains { $0.id == olderEvent.id })
    }
}

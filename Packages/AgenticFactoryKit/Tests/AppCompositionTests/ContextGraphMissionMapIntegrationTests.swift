// ABOUTME: AppCompositionTests/ContextGraphMissionMapIntegrationTests.swift
// ROLE: Интеграционные тесты живого радара query_context, авто-рескана по .fileChanged и портов Context Graph Mission Map.
// BOUNDARIES: Работает строго во временной песочнице без ~/.mcp-coop, системного Keychain и сети.
// CONTEXT: Верифицирует сквозную проводку AgentToolDispatcher -> AgentEventBus -> RuntimeEventStreamBinder -> OrchestrationStore.

@testable import AppComposition
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState
import Testing

@Suite("Context Graph Mission Map Integration")
@MainActor
struct ContextGraphMissionMapIntegrationTests {
    private func makeIsolatedContainer() throws -> (container: AppEnvironmentContainer, cleanup: () -> Void) {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-ctx-graph-tests-\(uniqueID)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let suiteName = "ai.mcpcoop.tests.contextgraph.\(uniqueID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let vault = PipelineTestKeychainVault()

        let container = AppEnvironmentContainer(
            profileRootURL: rootURL,
            userDefaults: defaults,
            llmKeychainStore: vault,
            mcpKeychainStore: vault,
            environmentOverride: [:]
        )
        return (
            container,
            {
                container.eventBinder.stop()
                defaults.removePersistentDomain(forName: suiteName)
                try? FileManager.default.removeItem(at: rootURL)
            }
        )
    }

    @Test("Эфемерный импульс query_context активирует радар в OrchestrationStore для активной сессии")
    func liveQueryContextPulseUpdatesStore() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        container.services.eventBus.publishContextQueryPulse(
            ContextGraphQueryPulseEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                nodeID: "graph:index"
            )
        )
        try await Task.sleep(for: .milliseconds(120))

        #expect(container.workbench.orchestration.contextGraphLiveActivity.activeNodeIDs.contains("graph:index"))
        #expect(container.workbench.orchestration.contextGraphLiveActivity.visitedNodeHitCounts["graph:index"] == 1)
    }

    @Test("Событие .fileChanged запускает дебаунсированный фоновый рескан графа контекста")
    func fileChangedTriggersDebouncedContextGraphRefresh() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let projectDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-ctx-project-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectDir) }

        await container.bootstrap()
        await container.workbench.projects.addProject(at: projectDir)
        let project = try #require(container.workbench.projects.projects.first)
        let scratch = try #require(await container.workbench.projects.createScratchSession())
        await container.workbench.projects.promoteScratchToProject(
            sessionID: scratch.sessionID,
            projectID: project.id
        )
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        let promoted = try #require(container.workbench.projects.selectedSession)
        #expect(!promoted.authority.mode.isScratch)

        let contextURL = projectDir.appendingPathComponent(".context", isDirectory: true)
        try FileManager.default.createDirectory(at: contextURL, withIntermediateDirectories: true)
        let indexMarkdown = """
        ---
        id: "graph:index"
        entityType: "GraphIndex"
        title: "Test Project"
        summary: "Test root index"
        layer: "CrossCutting"
        ---
        # Test Project
        """
        try indexMarkdown.write(
            to: contextURL.appendingPathComponent("index.md"),
            atomically: true,
            encoding: .utf8
        )

        let fileEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            payload: .fileChanged(
                directoryPath: ".context",
                fileName: "index.md",
                kind: .added,
                addedLines: 8,
                deletedLines: 0
            )
        )
        await container.services.eventBus.publish(fileEvent)
        for _ in 0..<25 {
            if (container.workbench.orchestration.contextGraph?.orderedNodes.count ?? 0) >= 1 {
                break
            }
            try await Task.sleep(for: .milliseconds(100))
        }

        let refreshedCount = container.workbench.orchestration.contextGraph?.orderedNodes.count ?? 0
        #expect(refreshedCount >= 1)
    }
}

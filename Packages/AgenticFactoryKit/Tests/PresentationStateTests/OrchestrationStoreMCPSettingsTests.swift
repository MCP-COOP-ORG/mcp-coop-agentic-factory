// ABOUTME: PresentationStateTests/OrchestrationStoreMCPSettingsTests.swift
// ROLE: Тесты разделённых Global и Project MCP операций в OrchestrationStore и маршрутизации SettingsSection.project.
// BOUNDARIES: @MainActor Swift Testing тесты над PresentationState и Domain с мок-портами без файловой системы.
// CONTEXT: Подтверждает независимость глобальных Коннекторов от активного проекта и принудительную изоляцию scope.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("OrchestrationStore — Global vs Project MCP Settings")
@MainActor
struct OrchestrationStoreMCPSettingsTests {
    @Test
    func `saveGlobalMCPServer и saveProjectMCPServer принудительно выставляют корректный scope`() async {
        let projectID = UUID()
        var savedGlobalScope: HarnessScope?
        var savedLocalScope: HarnessScope?

        let globalSnap = MCPServerSessionSnapshot(
            serverID: "global:harness",
            serverTitle: "harness",
            scope: .global,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp")
        )
        let projectSnapshot = ProjectMCPSettingsSnapshot(
            projectID: projectID,
            overriddenGlobalKeys: ["harness"]
        )

        let harnessPort = HarnessActionPort(
            loadGlobalMCPSettings: { [globalSnap] },
            saveGlobalMCPServer: { draft in
                savedGlobalScope = draft.scope
                return [globalSnap]
            },
            loadProjectMCPSettings: { _ in projectSnapshot },
            saveProjectMCPServer: { _, draft in
                savedLocalScope = draft.scope
                return projectSnapshot
            }
        )

        let store = OrchestrationStore(port: OrchestrationActionPort(harness: harnessPort))

        await store.loadGlobalMCPSettings()
        #expect(store.globalMCPSnapshots.count == 1)

        await store.saveGlobalMCPServer(
            HarnessMCPServerDescriptor(
                serverKey: "harness",
                scope: .local,
                transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp")
            )
        )
        #expect(savedGlobalScope == .global)

        await store.loadProjectMCPSettings(projectID: projectID)
        #expect(store.projectMCPSettings(for: projectID)?.overriddenGlobalKeys == ["harness"])

        await store.saveProjectMCPServer(
            HarnessMCPServerDescriptor(
                serverKey: "harness",
                scope: .global,
                transport: .streamableHTTP(url: "http://127.0.0.1:9999/mcp")
            ),
            projectID: projectID
        )
        #expect(savedLocalScope == .local)
    }

    @Test
    func `Мутация Global MCP инвалидирует кэш ProjectMCPSettings, а checkMCPServerHealth синхронизирует все проекции`(
    ) async {
        let projectID = UUID()
        let disconnectedSnap = MCPServerSessionSnapshot(
            serverID: "global:harness",
            serverTitle: "harness",
            scope: .global,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
            status: .disconnected
        )
        let connectedSnap = MCPServerSessionSnapshot(
            serverID: "global:harness",
            serverTitle: "harness",
            scope: .global,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
            status: .connected(toolsCount: 3, resourcesCount: 0, promptsCount: 0)
        )
        let projectSnapshot = ProjectMCPSettingsSnapshot(
            projectID: projectID,
            snapshotsByServerID: [disconnectedSnap.serverID: disconnectedSnap]
        )

        let harnessPort = HarnessActionPort(
            checkMCPServerHealth: { _, _ in connectedSnap },
            loadGlobalMCPSettings: { [disconnectedSnap] },
            saveGlobalMCPServer: { _ in [disconnectedSnap] },
            loadProjectMCPSettings: { _ in projectSnapshot }
        )

        let store = OrchestrationStore(port: OrchestrationActionPort(harness: harnessPort))
        await store.loadGlobalMCPSettings()
        await store.loadProjectMCPSettings(projectID: projectID)

        await store.checkMCPServerHealth(disconnectedSnap.serverID)
        #expect(store.mcpSnapshotsByServerID[disconnectedSnap.serverID]?.status.isConnected == true)
        #expect(store.globalMCPSnapshots.first?.status.isConnected == true)
        #expect(store.projectMCPSettings(for: projectID)?.snapshotsByServerID[disconnectedSnap.serverID]?.status
            .isConnected == true)

        await store.saveGlobalMCPServer(HarnessMCPServerDescriptor(snapshot: disconnectedSnap))
        #expect(store.projectMCPSettings(for: projectID) == nil)
    }

    @Test
    func `SettingsSection.project сохраняет editingServerKey для deep-link`() {
        let projectID = UUID()
        let section = SettingsSection.project(id: projectID, editingServerKey: "harness")
        if case let .project(resolvedID, resolvedKey) = section {
            #expect(resolvedID == projectID)
            #expect(resolvedKey == "harness")
        } else {
            Issue.record("Expected .project case")
        }
    }

    @Test
    func `checkProjectMCPServerHealth обновляет снимок только целевого проекта`() async {
        let projectA = UUID()
        let projectB = UUID()
        let serverID = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "harness")
        let disconnected = MCPServerSessionSnapshot(
            serverID: serverID,
            serverTitle: "harness",
            scope: .local,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
            status: .disconnected
        )
        let connected = MCPServerSessionSnapshot(
            serverID: serverID,
            serverTitle: "harness",
            scope: .local,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
            status: .connected(toolsCount: 4, resourcesCount: 0, promptsCount: 0)
        )

        let harnessPort = HarnessActionPort(
            loadProjectMCPSettings: { projectID in
                ProjectMCPSettingsSnapshot(
                    projectID: projectID,
                    snapshotsByServerID: [serverID: disconnected]
                )
            },
            checkProjectMCPServerHealth: { targetProjectID, targetServerID in
                targetProjectID == projectA && targetServerID == serverID ? connected : nil
            }
        )

        let store = OrchestrationStore(port: OrchestrationActionPort(harness: harnessPort))
        await store.loadProjectMCPSettings(projectID: projectA)
        await store.loadProjectMCPSettings(projectID: projectB)

        await store.checkProjectMCPServerHealth(projectID: projectA, serverID: serverID)

        #expect(store.projectMCPSettings(for: projectA)?.snapshotsByServerID[serverID]?.status.isConnected == true)
        #expect(store.projectMCPSettings(for: projectB)?.snapshotsByServerID[serverID]?.status.isConnected == false)
    }
}

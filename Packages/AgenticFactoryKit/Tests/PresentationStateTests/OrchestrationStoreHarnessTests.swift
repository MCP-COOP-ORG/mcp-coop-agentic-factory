// ABOUTME: PresentationStateTests/OrchestrationStoreHarnessTests.swift
// ROLE: Unit-тесты расширения OrchestrationStore+Harness (поагентные свитчеры, Role Defaults, MCP Pin/DnD, Health/OAuth).
// BOUNDARIES: Чистые @MainActor Swift Testing тесты с mock-портами без файлового I/O.
// CONTEXT: Верифицирует реактивные проекции и мутации 5-зонного пульта Harness Control Deck.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("OrchestrationStore Harness Control Deck")
@MainActor
struct OrchestrationStoreHarnessTests {
    private func makeUpdatedMCPSnapshot() -> MCPServerSessionSnapshot {
        MCPServerSessionSnapshot(
            serverID: PresentationPreviewSeeds.sampleMCPServerID,
            serverTitle: "Context7",
            scope: .local,
            transport: .streamableHTTP(url: "https://example.com/mcp"),
            status: .connected(toolsCount: 6, resourcesCount: 1, promptsCount: 0)
        )
    }

    @Test
    func `Per-agent toggles, save/reset role defaults, and MCP pin/health/OAuth`() async {
        var savedDefaults: (AgentActorTag, Set<String>)?
        var resetCalledFor: AgentActorTag?
        var pinnedSaved: SessionTileListSnapshot?
        var deletedSecret: (String, String)?

        let sa1 = AgentInstanceID(roleSlug: "explorer")
        let updatedSnapshot = makeUpdatedMCPSnapshot()
        let port = OrchestrationActionPort(harness: HarnessActionPort(
            saveAgentHarnessRoleDefaults: { tag, ids in savedDefaults = (tag, ids) },
            resetAgentHarnessToRoleDefaults: { _, tag in resetCalledFor = tag },
            saveMCPRibbonSnapshot: { _, snapshot in pinnedSaved = snapshot },
            checkMCPServerHealth: { _, _ in updatedSnapshot },
            authenticateMCPServerOAuth: { _, _ in updatedSnapshot },
            deleteMCPSecret: { serverID, envKey in deletedSecret = (serverID, envKey) }
        ))

        let store = OrchestrationStore(activeSessionID: UUID(), initialSnapshot: .previewSample, port: port)
        store.selectHarnessAgent(sa1)
        #expect(store.selectedHarnessAgentTag == sa1)

        if let firstRule = store.harnessCatalog?.rules.first {
            await verifyRoleDefaultsLifecycle(
                store: store,
                ruleID: firstRule.id,
                agent: sa1,
                savedDefaults: { savedDefaults?.0 },
                resetCalledFor: { resetCalledFor }
            )
        }

        await store.togglePinMCPServer(PresentationPreviewSeeds.sampleMCPServerID)
        #expect(store.isMCPServerPinned(PresentationPreviewSeeds.sampleMCPServerID))
        #expect(pinnedSaved?.pinnedTileIDs.contains(PresentationPreviewSeeds.sampleMCPServerID) == true)

        await store.checkMCPServerHealth(PresentationPreviewSeeds.sampleMCPServerID)
        #expect(store.mcpSnapshotsByServerID[PresentationPreviewSeeds.sampleMCPServerID]?.status == updatedSnapshot
            .status)

        await store.authenticateMCPServerOAuth(PresentationPreviewSeeds.sampleMCPServerID)
        #expect(store.mcpSnapshotsByServerID[PresentationPreviewSeeds.sampleMCPServerID]?.status == updatedSnapshot
            .status)

        // Hooks ignore Pin/DnD and stay in chronological lifecycle order
        if let firstHook = store.harnessCatalog?.hooks.first {
            await store.togglePinHarnessEntity(firstHook.id, kind: .hookEvent)
            #expect(store.isHarnessEntityPinned(firstHook.id, kind: .hookEvent) == false)
        }

        // Rules/Skills support Pin without jumping on toggle
        if let firstRule = store.harnessCatalog?.rules.first {
            await store.togglePinHarnessEntity(firstRule.id, kind: .rule)
            #expect(store.isHarnessEntityPinned(firstRule.id, kind: .rule) == true)
        }

        // Saving and deleting an MCP Keychain secret updates configuredMCPSecretKeysByServerID
        let serverID = PresentationPreviewSeeds.sampleMCPServerID
        await store.saveMCPSecret(serverID: serverID, envKey: "API_TOKEN", secretValue: "secret")
        #expect(store.configuredMCPSecretKeysByServerID[serverID]?.contains("API_TOKEN") == true)
        await store.deleteMCPSecret(serverID: serverID, envKey: "API_TOKEN")
        #expect(deletedSecret?.0 == serverID && deletedSecret?.1 == "API_TOKEN")
        #expect(store.configuredMCPSecretKeysByServerID[serverID]?.contains("API_TOKEN") != true)
    }

    private func verifyRoleDefaultsLifecycle(
        store: OrchestrationStore,
        ruleID: String,
        agent: AgentActorTag,
        savedDefaults: () -> AgentActorTag?,
        resetCalledFor: () -> AgentActorTag?
    ) async {
        #expect(store.isHarnessEntityEnabled(ruleID, for: agent) == true)
        await store.setHarnessEntityEnabled(ruleID, for: agent, isEnabled: false)
        #expect(store.isHarnessEntityEnabled(ruleID, for: agent) == false)
        #expect(store.harnessSummary(for: agent).hasSessionOverride == true)

        await store.saveCurrentHarnessAsRoleDefaults(for: agent)
        #expect(savedDefaults() == agent)
        #expect(store.harnessSummary(for: agent).hasSessionOverride == false)

        await store.resetHarnessToRoleDefaults(for: agent)
        #expect(resetCalledFor() == agent)
    }
}

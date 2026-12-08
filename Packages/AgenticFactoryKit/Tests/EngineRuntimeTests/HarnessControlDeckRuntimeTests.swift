// ABOUTME: EngineRuntimeTests/HarnessControlDeckRuntimeTests.swift
// ROLE: Тесты поагентной фильтрации харнесса в RuntimeTurnOrchestrator и сохранения Role Defaults в AgentCatalogStore.
// BOUNDARIES: Изолированные Swift Testing тесты поверх EngineRuntime и EngineSandbox во временной директории.
// CONTEXT: Проверяет корректное разделение корневого агента (default-on), субагентов (default-off) и сохранённых профилей agents.json.

import Domain
@testable import EngineRuntime
@testable import EngineSandbox
import Foundation
import Testing

@Suite("Harness Control Deck Runtime & Persistence")
struct HarnessControlDeckRuntimeTests {
    @Test
    func `AgentCatalogStore saves and reads hasCustomHarnessDefaults per agent`() throws {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("harness-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let store = AgentCatalogStore(homeDirectoryURL: tempHome)
        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)

        // Initially no custom defaults for explorer-1
        let initial = try store.roleDefaultDisabledHarnessIDsByAgent()
        #expect(initial[explorerID] == nil)

        try store.saveRoleDefaultDisabledHarnessIDs(["local:rule:a"], for: explorerID)
        let reloaded = try store.roleDefaultDisabledHarnessIDsByAgent()
        #expect(reloaded[explorerID] == ["local:rule:a"])
    }

    @Test
    func `RuntimeTurnOrchestrator resolves per-agent disabledHarnessIDs independently of root agent`() {
        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let catalog = AgentCatalogConfiguration(agents: [
            AgentManifestDescriptor(
                id: AgentInstanceID.defaultRoot.code,
                actorTag: .defaultRoot,
                name: "Coordinator",
                description: "",
                systemPrompt: ""
            ),
            AgentManifestDescriptor(
                id: explorerID.code,
                actorTag: explorerID,
                name: "Explorer",
                description: "",
                systemPrompt: "",
                disabledHarnessIDs: [],
                hasCustomHarnessDefaults: false
            )
        ])
        let harness = HarnessCatalogSnapshot(items: [
            HarnessEntityDescriptor(
                id: "local:rule:one",
                kind: .rule,
                scope: .local,
                title: "AGENTS.md",
                sourceDisplayPath: "AGENTS.md",
                canonicalFilePath: "/tmp/AGENTS.md",
                payload: .rule(sectionCount: 1, estimatedTokens: 100, sectionHeadings: [])
            )
        ])

        let rootDisabled = RuntimeTurnOrchestrator.resolveDisabledHarnessIDs(
            for: .defaultRoot,
            explicitOverrides: [:],
            in: catalog,
            harnessCatalog: harness
        )
        let explorerDisabled = RuntimeTurnOrchestrator.resolveDisabledHarnessIDs(
            for: explorerID,
            explicitOverrides: [:],
            in: catalog,
            harnessCatalog: harness
        )

        #expect(rootDisabled.isEmpty)
        #expect(explorerDisabled == ["local:rule:one"])
    }
}

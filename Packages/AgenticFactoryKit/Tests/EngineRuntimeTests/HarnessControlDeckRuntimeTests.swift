// ABOUTME: EngineRuntimeTests/HarnessControlDeckRuntimeTests.swift
// ROLE: Тесты поагентной фильтрации харнесса в RuntimeTurnOrchestrator и сохранения Role Defaults в AgentCatalogStore.
// BOUNDARIES: Изолированные Swift Testing тесты поверх EngineRuntime и EngineSandbox во временной директории.
// CONTEXT: Проверяет корректное разделение [MA] default-on, [SA] default-off и сохранённых профилей agents.json.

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
        let sa1 = AgentActorTag.subAgent(index: 1)

        // Initially no custom defaults for SA-1
        let initial = try store.roleDefaultDisabledHarnessIDsByAgent()
        #expect(initial[sa1] == nil)

        try store.saveRoleDefaultDisabledHarnessIDs(["local:rule:a"], for: sa1)
        let reloaded = try store.roleDefaultDisabledHarnessIDsByAgent()
        #expect(reloaded[sa1] == ["local:rule:a"])
    }

    @Test
    func `RuntimeTurnOrchestrator resolves per-agent disabledHarnessIDs independently of MA`() {
        let sa1 = AgentActorTag.subAgent(index: 1)
        let catalog = AgentCatalogConfiguration(agents: [
            AgentManifestDescriptor(id: "ma", actorTag: .mainAgent, name: "MA", description: "", systemPrompt: ""),
            AgentManifestDescriptor(
                id: "sa-1",
                actorTag: sa1,
                name: "SA1",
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

        let maDisabled = RuntimeTurnOrchestrator.resolveDisabledHarnessIDs(
            for: .mainAgent,
            explicitOverrides: [:],
            in: catalog,
            harnessCatalog: harness
        )
        let sa1Disabled = RuntimeTurnOrchestrator.resolveDisabledHarnessIDs(
            for: sa1,
            explicitOverrides: [:],
            in: catalog,
            harnessCatalog: harness
        )

        #expect(maDisabled.isEmpty)
        #expect(sa1Disabled == ["local:rule:one"])
    }
}

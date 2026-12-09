// ABOUTME: EngineSandboxTests/AgentCatalogStorePruningTests.swift
// ROLE: Модульные тесты безусловной очистки устаревших ролей в AgentCatalogStore при синхронизации с харнесом.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой ввод-вывод.
// CONTEXT: Верифицирует удаление устаревших манифестов ролей из agents.json без legacy-фолбэков.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("AgentCatalogStore Pruning Tests")
struct AgentCatalogStorePruningTests {
    @Test
    func `AgentCatalogStore безусловно удаляет устаревшие роли при synchronizeSystemHarnessDefaults`() throws {
        let tempHomeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-catalog-prune-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHomeURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempHomeURL) }

        let obsoleteSlugs = ["backend", "frontend", "devops", "data", "business_analyst"]
        let legacyManifests = obsoleteSlugs.map { slug in
            var manifest = AgentManifestDescriptor.fallbackDefaultManifest(
                for: AgentInstanceID(roleSlug: slug, ordinal: 1)
            )
            manifest.systemPrompt = "Customized obsolete prompt"
            return manifest
        }
        let store = AgentCatalogStore(
            homeDirectoryURL: tempHomeURL,
            systemHarnessProvider: PruningMockHarnessProvider()
        )
        try store.saveCatalogConfiguration(AgentCatalogConfiguration(agents: legacyManifests))

        let reloaded = try store.loadCatalogConfiguration()
        let reloadedSlugs = Set(reloaded.agents.map(\.actorTag.roleSlug))
        #expect(reloadedSlugs == ["coordinator", "implementer", "debugger"])
        for obsolete in obsoleteSlugs {
            #expect(!reloadedSlugs.contains(obsolete))
        }
    }
}

private struct PruningMockBlueprint: SystemHarnessBlueprintProtocol {
    let promptNodes: [SystemHarnessPromptNode] = SystemHarnessPromptNode.defaultStandardNodes
    let allowedToolKinds: [AgentToolKind] = [.readFile, .completeHandoff]
    let enabledCommandKinds: [AgentHarnessCommandKind] = [.readFile, .completeHandoff]
    let routePolicy = SystemHarnessCognitiveRoutePolicy()
}

private struct PruningMockHarnessProvider: SystemHarnessProviding {
    let skillsCatalogIntroInstruction = ""
    let toolUseGuidelinesText = ""
    let maxReActIterationsReachedNotice = ""

    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        ["coordinator", "implementer", "debugger"].map { slug in
            SystemHarnessAgentRoleSpec.defaultFallbackSpec(forRoleSlug: slug, summary: slug)
        }
    }

    func blueprint(for actorTag: AgentInstanceID) -> any SystemHarnessBlueprintProtocol {
        PruningMockBlueprint()
    }

    func defaultRoleDescription(for actorTag: AgentInstanceID) -> String {
        actorTag.roleSlug
    }

    func defaultSystemPrompt(for actorTag: AgentInstanceID) -> String {
        actorTag.roleSlug
    }

    func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition {
        AgentToolDefinition(name: kind.rawValue, description: "", properties: [])
    }

    func commandSummary(for kind: AgentHarnessCommandKind) -> String {
        ""
    }
}

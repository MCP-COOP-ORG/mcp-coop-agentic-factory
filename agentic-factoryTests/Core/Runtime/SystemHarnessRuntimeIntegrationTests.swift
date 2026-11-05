//
//  SystemHarnessRuntimeIntegrationTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Интеграционные SDD-тесты системного харнеса: DRY схем и команд (AC-7), синхронизация бандла при ребилде и защита кастомных промптов (AC-6)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SystemHarness Runtime Integration SDD Tests (AC-6, AC-7, AC-8)", .serialized)
struct SystemHarnessRuntimeIntegrationTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-harness-runtime-test-"
        static let updatedPrompt = "Updated Orchestrator Prompt from Rebuild"
        static let updatedDescription = "Updated Orchestrator Description from Rebuild"
        static let customUserPrompt = "Custom User Defined Orchestrator Instructions"
    }

    private static let toolCommandPairs: [(AgentHarnessCommandKind, AgentToolKind)] = [
        (.readFile, .readFile),
        (.writeFile, .writeFile),
        (.editFile, .editFile),
        (.searchCodebase, .searchCodebase),
        (.runCommand, .runCommand)
    ]

    private static func makeUpdatedProvider() -> DefaultSystemHarnessProvider {
        let base = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()
        let updated = SystemHarnessDatasetSnapshot(
            orchestratorSystemPrompt: Tokens.updatedPrompt,
            subagentPromptTemplate: base.subagentPromptTemplate,
            orchestratorDescription: Tokens.updatedDescription,
            subagentDescription: base.subagentDescription,
            toolUseGuidelines: base.toolUseGuidelines,
            skillsIntroInstruction: base.skillsIntroInstruction,
            maxReActIterationsReachedNotice: base.maxReActIterationsReachedNotice,
            toolDefinitionsByKind: base.toolDefinitionsByKind,
            commandSummariesByKind: base.commandSummariesByKind
        )
        return DefaultSystemHarnessProvider(snapshot: updated)
    }

    // MARK: - AC-7: 100% DRY между схемами инструментов и сводками команд

    @Test("AC-7: All 5 base coding commands match their tool definition descriptions exactly")
    func baseCodingCommandsMatchToolDefinitionDescriptions() {
        for (cmdKind, toolKind) in Self.toolCommandPairs {
            let toolDesc = toolKind.defaultDefinition.description
            #expect(!toolDesc.isEmpty)
            #expect(cmdKind.defaultSummary == toolDesc)
        }
    }

    // MARK: - AC-6: Приоритет бандла SystemHarness над дефолтным agents.json при ребилде

    @Test("AC-6: Rebuild updates default orchestrator manifest if prompt was not customized")
    func rebuildUpdatesDefaultOrchestratorManifestWhenNotCustomized() throws {
        let tempHome = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let initialStore = AgentCatalogStore(homeDirectoryURL: tempHome)
        let initialConfig = try initialStore.loadCatalogConfiguration()
        let initialManifest = initialConfig.manifest(for: .mainAgent)
        #expect(!initialManifest.isCustomSystemPrompt)

        let updatedProvider = Self.makeUpdatedProvider()
        let updatedStore = AgentCatalogStore(homeDirectoryURL: tempHome, systemHarnessProvider: updatedProvider)
        let reloadedConfig = try updatedStore.loadCatalogConfiguration()
        let reloadedManifest = reloadedConfig.manifest(for: .mainAgent)

        #expect(reloadedManifest.systemPrompt == Tokens.updatedPrompt)
        #expect(reloadedManifest.description == Tokens.updatedDescription)
        #expect(!reloadedManifest.isCustomSystemPrompt)
    }

    // MARK: - AC-6: Защита кастомного системного промпта пользователя от затирания

    @Test("AC-6: User custom system prompt is preserved and not overwritten on rebuild")
    func customSystemPromptIsPreservedAcrossRebuilds() throws {
        let tempHome = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let initialStore = AgentCatalogStore(homeDirectoryURL: tempHome)
        var config = try initialStore.loadCatalogConfiguration()
        var manifest = config.manifest(for: .mainAgent)

        manifest.systemPrompt = Tokens.customUserPrompt
        #expect(manifest.isCustomSystemPrompt)

        config.upsertAgent(manifest)
        try initialStore.saveCatalogConfiguration(config)

        let updatedProvider = Self.makeUpdatedProvider()
        let updatedStore = AgentCatalogStore(homeDirectoryURL: tempHome, systemHarnessProvider: updatedProvider)
        let reloadedConfig = try updatedStore.loadCatalogConfiguration()
        let reloadedManifest = reloadedConfig.manifest(for: .mainAgent)

        #expect(reloadedManifest.systemPrompt == Tokens.customUserPrompt)
        #expect(reloadedManifest.isCustomSystemPrompt)
        #expect(reloadedManifest.systemPrompt != Tokens.updatedPrompt)
    }
}

//
//  SystemHarnessTopologyGraphTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты декларативных графов системного харнеса, изоляции саб-агентов и подменяемости топологии (SDD AC-4, AC-5, AC-8 / DIP / OCP)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SystemHarness Topology Graph & Provider Tests (AC-4, AC-5, AC-8)", .serialized)
struct SystemHarnessTopologyGraphTests {
    private static let mockGraphID = "test.harness.mock.minimal.graph"
    private static let mockMaxIterations = 3
    private static let expectedExplorerSlug = "explorer"

    private struct MockMinimalBlueprint: SystemHarnessBlueprintProtocol, Sendable {
        let id: String = SystemHarnessTopologyGraphTests.mockGraphID
        let promptNodes: [SystemHarnessPromptNode] = [
            .agentIdentityPrompt,
            .toolUseGuidelines(onlyWhenToolsActive: false)
        ]
        let allowedToolKinds: [AgentToolKind] = [.readFile]
        let enabledCommandKinds: [AgentHarnessCommandKind] = [.readFile]
        let routePolicy = SystemHarnessCognitiveRoutePolicy(
            initialStepModule: .execution,
            toolContinuationModule: .execution,
            fallbackToInitialModule: false,
            maxReActIterations: SystemHarnessTopologyGraphTests.mockMaxIterations
        )
    }

    @Test("AC-4: DeclarativeAgentHarnessGraph for [MA] includes all non-browser workspace tools, commands and default thinking->execution policy")
    func orchestratorGraphIncludesAllToolsAndCommands() {
        let provider = DefaultSystemHarnessProvider.shared
        let blueprint = provider.blueprint(for: .mainAgent)
        let expectedOrchestratorTools = AgentToolKind.allCases.filter { !$0.isBrowserTool }
        let expectedOrchestratorCommands = AgentHarnessCommandKind.allCases.filter { !$0.isBrowserCommand }

        #expect(blueprint.id == SystemHarnessTokens.defaultOrchestratorGraphID)
        #expect(blueprint.allowedToolKinds == expectedOrchestratorTools)
        #expect(blueprint.enabledCommandKinds == expectedOrchestratorCommands)
        #expect(blueprint.routePolicy.initialStepModule == .thinking)
        #expect(blueprint.routePolicy.toolContinuationModule == .execution)
        #expect(blueprint.routePolicy.fallbackToInitialModule == true)
        #expect(blueprint.routePolicy.maxReActIterations == AgentToolTokens.maxReActIterations)

        let allowedTools = provider.allowedToolDefinitions(for: .mainAgent)
        #expect(allowedTools.count == expectedOrchestratorTools.count)
    }

    @Test("AC-5 & AC-8: Resident subagent [SA-1] Explorer uses declarative least-privilege graph while unmapped subagent renders fallback badge")
    func subagentGraphRestrictsManagementCommandsAndRendersBadge() {
        let provider = DefaultSystemHarnessProvider.shared
        let actorTag = AgentActorTag.subAgent(index: SystemHarnessTokens.defaultFirstSubAgentIndex)
        let blueprint = provider.blueprint(for: actorTag)

        #expect(blueprint.id == "\(SystemHarnessTokens.declarativeGraphIDPrefix)\(Self.expectedExplorerSlug)")
        #expect(blueprint.allowedToolKinds == [.readFile, .searchCodebase, .queryContext])
        #expect(blueprint.enabledCommandKinds == [.readFile, .searchCodebase, .queryContext])
        #expect(!blueprint.promptNodes.contains(.projectContextGraphIndex))

        let forbiddenKinds: [AgentHarnessCommandKind] = [.delegateSubagent, .spawnSubagent, .bindSkill, .bindMCP, .proposeHarnessEdit]
        for forbidden in forbiddenKinds {
            #expect(!blueprint.enabledCommandKinds.contains(forbidden))
        }

        let explorerSpec = provider.roleSpec(for: actorTag)
        let explorerPrompt = provider.defaultSystemPrompt(for: actorTag)
        #expect(explorerPrompt.contains(actorTag.bracketedBadge))
        #expect(explorerPrompt.contains(explorerSpec.displayName))

        let fallbackSubagentTag = AgentActorTag.subAgent(index: provider.declaredSquadAgents.count)
        let fallbackPrompt = provider.defaultSystemPrompt(for: fallbackSubagentTag)
        #expect(fallbackPrompt.contains(fallbackSubagentTag.bracketedBadge))
        #expect(fallbackPrompt.contains(fallbackSubagentTag.defaultRoleTitle))
    }

    @Test("AC-8: Blueprint replaceability allows custom minimal topology injection into provider and builder")
    func customBlueprintCanBeInjectedIntoProviderAndBuilder() {
        let customBlueprint = MockMinimalBlueprint()
        let customProvider = DefaultSystemHarnessProvider(
            customBlueprintsByActor: [.mainAgent: customBlueprint]
        )

        let resolvedBlueprint = customProvider.blueprint(for: .mainAgent)
        #expect(resolvedBlueprint.id == Self.mockGraphID)
        #expect(resolvedBlueprint.routePolicy.maxReActIterations == Self.mockMaxIterations)

        let allowedTools = customProvider.allowedToolDefinitions(for: .mainAgent)
        #expect(allowedTools.count == 1)
        #expect(allowedTools.first?.name == AgentToolKind.readFile.rawValue)

        let builder = HarnessSystemPromptBuilder(systemHarnessProvider: customProvider)
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let output = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: false
        )

        #expect(output.systemPrompt.contains(manifest.systemPrompt))
        #expect(output.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
        #expect(output.allowedReadOnlySkillDirectoryPaths.isEmpty)
    }
}

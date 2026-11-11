//
//  SystemHarnessSquadAndBlueprintsTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты декларативного отряда резидентных саб-агентов (agentSquad), ролевых политик наименьших привилегий, графа DeclarativeAgentHarnessGraph, схемы delegate_subagent и обратной совместимости JSONL-событий (AC-1..AC-4, AC-6..AC-11 / Swift Testing / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SystemHarness Declarative Squad & Blueprints Tests (AC-1..AC-11)")
struct SystemHarnessSquadAndBlueprintsTests {
    private enum Tokens {
        static let explorerUpperInput = "EXPLORER"
        static let implementerMixedInput = "Implementer"
        static let reviewerSlugInput = "reviewer"
        static let expectedExplorerSlug = "explorer"
        static let expectedExplorerDisplayName = "Explorer"
        static let expectedImplementerSlug = "implementer"
        static let expectedImplementerDisplayName = "Implementer"
        static let expectedReviewerDisplayName = "Reviewer"
        static let browserSlugInput = "browser"
        static let expectedBrowserDisplayName = "Browser"
        static let sa1LowerCode = "sa-1"
        static let sa2BracketedWithColon = " [SA-2]: "
        static let sa3Bracketed = "[SA-3]"
        static let sa4LowerCode = "sa-4"
        static let expectedDeclaredSquadCount = 5
        static let expectedBrowserMaxIterations = 12
        static let expectedBrowserDepth = 1
        static let maLowerCode = "ma"
        static let invalidZeroSubagent = "SA-0"
        static let invalidAlphaSubagent = "SA-xyz"
        static let unknownRoleSlug = "unknown-agent"
        static let customOrchestratorPrompt = "Custom User Orchestrator System Prompt"

        static let sampleNodeID = "contract:runtime.subagent-orchestration"
        static let sampleNodeStem = "con-runtime-subagent-orchestration"
        static let sampleNodeTitle = "Declarative Subagent Squad"
        static let sampleNodeSummary = "Subagent squad orchestration contract."
        static let sampleNodeBody = "# Contract\nDeclarative squad invariants."
        static let sampleNodeDate = "2026-11-11"
        static let sampleNodeCanonicalPath = "/tmp/.context/entities/contracts/con-runtime-subagent-orchestration.md"
        static let sampleNodeRelativePath = ".context/entities/contracts/con-runtime-subagent-orchestration.md"

        static let sampleBrief = "Investigate AgentKernel lifecycle transitions"
        static let sampleRelativeFilePath = "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
        static let sampleFileTokens = 420
        static let sampleWindowTokens = 2_450
        static let sampleScopedMaxDepth = 1
        static let expectedExplorerDepth = 1
        static let expectedImplementerDepth = 2
        static let expectedReviewerDepth = 1

        static let verdictApprovedMarker = "VERDICT: APPROVED"
        static let verdictChangesRequestedMarker = "VERDICT: CHANGES_REQUESTED"

        static let legacyTaskGoal = "Inspect legacy slice"
        static let legacyAllowedPath = "agentic-factory/Domain"
    }

    // MARK: - AC-1 & AC-2: Декларативный отряд agentSquad, разрешение ролей и синхронизация каталога

    @Test("AC-1 & AC-2: Loads 5 declarative squad roles (including [SA-4] Browser) with exact indentation levels and resolves subagents without hardcode")
    func loadsDeclarativeSquadAndResolvesSubagents() throws {
        let provider = DefaultSystemHarnessProvider.shared
        let specs = provider.declaredSquadSpecs
        let expectedAgents: [AgentActorTag] = AgentActorTag.sampleMultiAgentSquad + [.subAgent(index: 4)]

        #expect(specs.count == Tokens.expectedDeclaredSquadCount)
        #expect(provider.declaredSquadAgents == expectedAgents)

        let maSpec = provider.roleSpec(for: .mainAgent)
        #expect(maSpec.roleSlug == SubagentOrchestrationTokens.orchestratorRoleSlug)
        #expect(maSpec.displayName == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(maSpec.indentationLevel == SubagentOrchestrationTokens.mainAgentIndentationLevel)

        let explorerSpec = provider.roleSpec(for: .subAgent(index: 1))
        let implementerSpec = provider.roleSpec(for: .subAgent(index: 2))
        let reviewerSpec = provider.roleSpec(for: .subAgent(index: 3))
        let browserSpec = provider.roleSpec(for: .subAgent(index: 4))

        #expect(explorerSpec.roleSlug == Tokens.expectedExplorerSlug)
        #expect(explorerSpec.displayName == Tokens.expectedExplorerDisplayName)
        #expect(explorerSpec.indentationLevel == SubagentOrchestrationTokens.subagentIndentationLevel)

        #expect(implementerSpec.roleSlug == Tokens.expectedImplementerSlug)
        #expect(implementerSpec.displayName == Tokens.expectedImplementerDisplayName)
        #expect(implementerSpec.indentationLevel == SubagentOrchestrationTokens.subagentIndentationLevel)

        #expect(reviewerSpec.roleSlug == Tokens.reviewerSlugInput)
        #expect(reviewerSpec.displayName == Tokens.expectedReviewerDisplayName)
        #expect(reviewerSpec.indentationLevel == SubagentOrchestrationTokens.subagentIndentationLevel)

        #expect(browserSpec.roleSlug == Tokens.browserSlugInput)
        #expect(browserSpec.displayName == Tokens.expectedBrowserDisplayName)
        #expect(browserSpec.indentationLevel == SubagentOrchestrationTokens.subagentIndentationLevel)

        // Проверка AgentActorTag.parse(code:)
        #expect(AgentActorTag.parse(code: Tokens.maLowerCode) == .mainAgent)
        #expect(AgentActorTag.parse(code: AgentActorTag.mainAgent.bracketedBadge) == .mainAgent)
        #expect(AgentActorTag.parse(code: Tokens.sa1LowerCode) == .subAgent(index: 1))
        #expect(AgentActorTag.parse(code: Tokens.sa2BracketedWithColon) == .subAgent(index: 2))
        #expect(AgentActorTag.parse(code: Tokens.sa4LowerCode) == .subAgent(index: 4))
        #expect(AgentActorTag.parse(code: Tokens.invalidZeroSubagent) == nil)
        #expect(AgentActorTag.parse(code: Tokens.invalidAlphaSubagent) == nil)
        #expect(AgentActorTag.parse(code: SystemHarnessTokens.emptyString) == nil)

        // Проверка resolveSubagent(by:) по slug, коду и бейджу + отклонение MA и неизвестных ролей
        #expect(provider.resolveSubagent(by: Tokens.explorerUpperInput)?.actorTag == .subAgent(index: 1))
        #expect(provider.resolveSubagent(by: Tokens.sa1LowerCode)?.actorTag == .subAgent(index: 1))
        #expect(provider.resolveSubagent(by: Tokens.implementerMixedInput)?.actorTag == .subAgent(index: 2))
        #expect(provider.resolveSubagent(by: Tokens.sa2BracketedWithColon)?.actorTag == .subAgent(index: 2))
        #expect(provider.resolveSubagent(by: Tokens.reviewerSlugInput)?.actorTag == .subAgent(index: 3))
        #expect(provider.resolveSubagent(by: Tokens.sa3Bracketed)?.actorTag == .subAgent(index: 3))
        #expect(provider.resolveSubagent(by: Tokens.browserSlugInput)?.actorTag == .subAgent(index: 4))
        #expect(provider.resolveSubagent(by: Tokens.sa4LowerCode)?.actorTag == .subAgent(index: 4))

        #expect(provider.resolveSubagent(by: AgentActorTag.mainAgent.code) == nil)
        #expect(provider.resolveSubagent(by: AgentActorTag.mainAgent.bracketedBadge) == nil)
        #expect(provider.resolveSubagent(by: SubagentOrchestrationTokens.orchestratorRoleSlug) == nil)
        #expect(provider.resolveSubagent(by: Tokens.unknownRoleSlug) == nil)

        // Проверка defaultSquadConfiguration и досеивания резидентных саб-агентов в legacy-каталог
        let squadCatalog = AgentCatalogConfiguration.defaultSquadConfiguration(using: provider)
        #expect(squadCatalog.agents.map(\.actorTag) == provider.declaredSquadAgents)

        var legacyCatalog = AgentCatalogConfiguration.defaultOrchestratorConfiguration()
        var customMA = legacyCatalog.manifest(for: .mainAgent)
        customMA.systemPrompt = Tokens.customOrchestratorPrompt
        legacyCatalog.upsertAgent(customMA)
        legacyCatalog.synchronizeSystemHarnessDefaults(using: provider)

        #expect(legacyCatalog.agents.count == provider.declaredSquadAgents.count)
        #expect(legacyCatalog.manifest(for: .mainAgent).systemPrompt == Tokens.customOrchestratorPrompt)
        let seededExplorer = try #require(legacyCatalog.agents.first { $0.actorTag == .subAgent(index: 1) })
        #expect(seededExplorer.name == explorerSpec.displayName)
        #expect(!seededExplorer.harnessCommands.isEmpty)
    }

    // MARK: - AC-8 & AC-9: Наименьшие привилегии ролей и политики MCP

    @Test("AC-8 & AC-9: Enforces role least-privilege tools, filesystemWriteAllowed and SubagentMCPAccessPolicy")
    func enforcesRoleLeastPrivilegeAndMCPAccessPolicy() {
        let provider = DefaultSystemHarnessProvider.shared

        let orchestrator = provider.roleSpec(for: .mainAgent)
        #expect(orchestrator.filesystemWriteAllowed)
        #expect(orchestrator.mcpAccessPolicy == .inherited)
        #expect(orchestrator.allowedToolKinds.contains(.delegateSubagent))
        #expect(orchestrator.capabilityFlags.subagentSpawningSupported)
        #expect(orchestrator.capabilityFlags.harnessMutationSupported)
        #expect(orchestrator.capabilityFlags.sandboxExecutionSupported)

        let explorer = provider.roleSpec(for: .subAgent(index: 1))
        #expect(explorer.allowedToolKinds == [.readFile, .searchCodebase, .queryContext])
        #expect(explorer.mcpAccessPolicy == .readOnly)
        #expect(explorer.mcpAccessPolicy.allowsMCPAccess)
        #expect(!explorer.mcpAccessPolicy.allowsMutatingMCPTools)
        #expect(!explorer.filesystemWriteAllowed)
        #expect(!explorer.capabilityFlags.sandboxExecutionSupported)
        #expect(!explorer.capabilityFlags.subagentSpawningSupported)

        let implementer = provider.roleSpec(for: .subAgent(index: 2))
        #expect(implementer.allowedToolKinds == [.readFile, .writeFile, .editFile, .searchCodebase, .runCommand, .queryContext])
        #expect(implementer.mcpAccessPolicy == .inherited)
        #expect(implementer.mcpAccessPolicy.allowsMutatingMCPTools)
        #expect(implementer.filesystemWriteAllowed)
        #expect(implementer.capabilityFlags.sandboxExecutionSupported)
        #expect(!implementer.capabilityFlags.subagentSpawningSupported)

        let reviewer = provider.roleSpec(for: .subAgent(index: 3))
        #expect(reviewer.allowedToolKinds == [.readFile, .searchCodebase, .runCommand, .queryContext])
        #expect(!reviewer.allowedToolKinds.contains(.writeFile))
        #expect(!reviewer.allowedToolKinds.contains(.editFile))
        #expect(reviewer.mcpAccessPolicy == .readOnly)
        #expect(!reviewer.filesystemWriteAllowed)
        #expect(reviewer.capabilityFlags.sandboxExecutionSupported)
        #expect(!reviewer.capabilityFlags.subagentSpawningSupported)

        let browser = provider.roleSpec(for: .subAgent(index: 4))
        #expect(browser.allowedToolKinds == [.browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot])
        #expect(!browser.allowedToolKinds.contains(.writeFile))
        #expect(!browser.allowedToolKinds.contains(.editFile))
        #expect(!browser.allowedToolKinds.contains(.runCommand))
        #expect(browser.mcpAccessPolicy == .none)
        #expect(!browser.filesystemWriteAllowed)
        #expect(!browser.capabilityFlags.sandboxExecutionSupported)
        #expect(!browser.capabilityFlags.subagentSpawningSupported)

        #expect(!SubagentMCPAccessPolicy.none.allowsMCPAccess)
        #expect(!SubagentMCPAccessPolicy.none.allowsMutatingMCPTools)
    }

    // MARK: - AC-7 & AC-10: Топология DeclarativeAgentHarnessGraph и отсутствие утечки <context_graph_index>

    @Test("AC-7 & AC-10: Subagent blueprints use .execution slot, per-role iteration limits, and omit <context_graph_index>")
    func declarativeBlueprintsOmitGlobalContextIndexAndPreserveRolePrompts() {
        let provider = DefaultSystemHarnessProvider.shared
        let builder = HarnessSystemPromptBuilder(systemHarnessProvider: provider)
        let sampleGraph = Self.makeSampleContextGraphSnapshot()

        let maBlueprint = provider.blueprint(for: .mainAgent)
        #expect(maBlueprint.promptNodes.contains(.projectContextGraphIndex))
        #expect(maBlueprint.routePolicy.initialStepModule == .thinking)
        #expect(maBlueprint.routePolicy.toolContinuationModule == .execution)
        #expect(maBlueprint.routePolicy.maxReActIterations == AgentToolTokens.maxReActIterations)

        let maManifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent, using: provider)
        let maCompiled = builder.build(
            manifest: maManifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: sampleGraph,
            contextGraphMode: .enabled,
            moduleKind: .thinking,
            engineeringMode: .loop
        )
        #expect(maCompiled.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(maCompiled.systemPrompt.contains(AgentToolTokens.contextGraphIndexCloseTag))
        #expect(maCompiled.systemPrompt.contains(Tokens.sampleNodeID))
        #expect(maCompiled.systemPrompt.contains(Tokens.sampleNodeTitle))
        #expect(maCompiled.systemPrompt.contains(AgentToolTokens.delegateSubagentToolName))

        let subagentTags: [AgentActorTag] = [.subAgent(index: 1), .subAgent(index: 2), .subAgent(index: 3), .subAgent(index: 4)]
        let expectedMaxIterations = [
            SubagentOrchestrationTokens.defaultFastSubagentMaxIterations,
            AgentToolTokens.maxReActIterations,
            SubagentOrchestrationTokens.defaultFastSubagentMaxIterations,
            Tokens.expectedBrowserMaxIterations
        ]
        let expectedDepths = [
            Tokens.expectedExplorerDepth,
            Tokens.expectedImplementerDepth,
            Tokens.expectedReviewerDepth,
            Tokens.expectedBrowserDepth
        ]

        for (offset, tag) in subagentTags.enumerated() {
            let spec = provider.roleSpec(for: tag)
            let blueprint = provider.blueprint(for: tag)

            #expect(!spec.includesContextGraphIndex)
            #expect(spec.maxContextGraphDepth == expectedDepths[offset])
            #expect(!blueprint.promptNodes.contains(.projectContextGraphIndex))
            #expect(blueprint.routePolicy.initialStepModule == .execution)
            #expect(blueprint.routePolicy.toolContinuationModule == .execution)
            #expect(blueprint.routePolicy.maxReActIterations == expectedMaxIterations[offset])

            let manifest = AgentManifestDescriptor.defaultManifest(for: tag, using: provider)
            let compiled = builder.build(
                manifest: manifest,
                harnessCatalog: .empty,
                disabledHarnessIDs: [],
                includeToolGuidelines: true,
                contextGraph: sampleGraph,
                contextGraphMode: .enabled,
                moduleKind: .execution,
                engineeringMode: .loop
            )

            #expect(!compiled.systemPrompt.contains(AgentToolTokens.contextGraphIndexCloseTag))
            #expect(!compiled.systemPrompt.contains(Tokens.sampleNodeID))
            #expect(!compiled.systemPrompt.contains(Tokens.sampleNodeTitle))
            #expect(compiled.systemPrompt.contains(tag.bracketedBadge))
            #expect(compiled.systemPrompt.contains(spec.displayName))
        }

        let implementerPrompt = provider.defaultSystemPrompt(for: .subAgent(index: 2))
        #expect(implementerPrompt.contains(AgentToolTokens.executionArchitecturalBlockerPrefix))

        let reviewerPrompt = provider.defaultSystemPrompt(for: .subAgent(index: 3))
        #expect(reviewerPrompt.contains(Tokens.verdictApprovedMarker))
        #expect(reviewerPrompt.contains(Tokens.verdictChangesRequestedMarker))
    }

    // MARK: - AC-3, AC-4, AC-6 & AC-11: Схема delegate_subagent, стейт-машина и обратная совместимость JSONL

    @Test("AC-3, AC-4, AC-6 & AC-10: Validates delegate_subagent schema, lifecycle helpers, scoped context and Codable compatibility")
    func validatesDelegateSubagentSchemaLifecycleAndCodableCompatibility() throws {
        let provider = DefaultSystemHarnessProvider.shared
        let delegateSchema = provider.toolDefinition(for: .delegateSubagent)

        #expect(delegateSchema.name == AgentToolTokens.delegateSubagentToolName)
        #expect(delegateSchema.requiredParameters == [AgentToolTokens.agentParam, AgentToolTokens.objectiveParam])
        let propertyNames = delegateSchema.properties.map(\.name)
        #expect(propertyNames == [
            AgentToolTokens.agentParam,
            AgentToolTokens.objectiveParam,
            AgentToolTokens.targetContextNodesParam,
            AgentToolTokens.allowedPathsParam,
            AgentToolTokens.resetContextParam
        ])
        #expect(!AgentToolKind.delegateSubagent.isReadOnlyDiscovery)
        #expect(AgentToolKind.delegateSubagent.isAllowedInThinkingWhenExecutionActive)

        // Проверка SubagentLifecycleState
        #expect(!SubagentLifecycleState.sleeping.isWorking)
        #expect(!SubagentLifecycleState.sleeping.hasWarmMemory)
        #expect(!SubagentLifecycleState.sleeping.canStop)
        #expect(!SubagentLifecycleState.sleeping.canResetToSleep)

        #expect(SubagentLifecycleState.working.isWorking)
        #expect(SubagentLifecycleState.working.hasWarmMemory)
        #expect(SubagentLifecycleState.working.canStop)
        #expect(!SubagentLifecycleState.working.canResetToSleep)

        #expect(!SubagentLifecycleState.standby.isWorking)
        #expect(SubagentLifecycleState.standby.hasWarmMemory)
        #expect(!SubagentLifecycleState.standby.canStop)
        #expect(SubagentLifecycleState.standby.canResetToSleep)

        #expect(!SubagentLifecycleState.stopped.isWorking)
        #expect(SubagentLifecycleState.stopped.hasWarmMemory)
        #expect(!SubagentLifecycleState.stopped.canStop)
        #expect(SubagentLifecycleState.stopped.canResetToSleep)

        // Проверка SubagentWorkingContextSnapshot и AgentToolExecutionContext.withSubagentContextScope
        #expect(SubagentWorkingContextSnapshot.empty.isEmpty)
        let populatedSnapshot = SubagentWorkingContextSnapshot(
            activeBrief: Tokens.sampleBrief,
            recommendedNodeIDs: [Tokens.sampleNodeStem],
            queriedNodeIDs: [Tokens.sampleNodeID],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: Tokens.sampleRelativeFilePath,
                    wasModified: false,
                    estimatedTokens: Tokens.sampleFileTokens
                )
            ],
            estimatedWindowTokens: Tokens.sampleWindowTokens
        )
        #expect(!populatedSnapshot.isEmpty)

        let tempURL = FileManager.default.temporaryDirectory
        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempURL)
        let baseContext = AgentToolExecutionContext(workspaceAuthority: authority)
        let scopedContext = baseContext
            .withSubagentContextScope(nodeIDs: [Tokens.sampleNodeID], maxDepth: Tokens.sampleScopedMaxDepth)
            .withCognitiveRouting(moduleKind: .execution, isExecutionModuleActive: true)
        #expect(scopedContext.scopedContextNodeIDs == [Tokens.sampleNodeID])
        #expect(scopedContext.maxScopedContextDepth == Tokens.sampleScopedMaxDepth)

        // Обратная совместимость декодирования старого JSON SubagentContextSlice (без targetContextNodeIDs и resetContext)
        let sliceID = UUID()
        let parentSessionID = UUID()
        let parentEventID = UUID()
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        let legacyDictionary: [String: Any] = [
            "id": sliceID.uuidString,
            "parentSessionID": parentSessionID.uuidString,
            "parentEventID": parentEventID.uuidString,
            "targetSubagentTag": try JSONSerialization.jsonObject(with: encoder.encode(AgentActorTag.subAgent(index: 1))),
            "taskGoal": Tokens.legacyTaskGoal,
            "allowedRelativePaths": [Tokens.legacyAllowedPath]
        ]
        let legacyData = try JSONSerialization.data(withJSONObject: legacyDictionary)
        let decodedLegacySlice = try decoder.decode(SubagentContextSlice.self, from: legacyData)
        #expect(decodedLegacySlice.id == sliceID)
        #expect(decodedLegacySlice.parentActorTag == .mainAgent)
        #expect(decodedLegacySlice.targetContextNodeIDs.isEmpty)
        #expect(!decodedLegacySlice.resetContext)

        // Полный round-trip нового SubagentContextSlice и AgentSessionEventPayload.subagentStateChanged
        let modernSlice = SubagentContextSlice(
            id: sliceID,
            parentSessionID: parentSessionID,
            parentEventID: parentEventID,
            targetSubagentTag: .subAgent(index: 2),
            taskGoal: Tokens.sampleBrief,
            allowedRelativePaths: [Tokens.legacyAllowedPath],
            targetContextNodeIDs: [Tokens.sampleNodeID],
            resetContext: true
        )
        let modernSliceData = try encoder.encode(modernSlice)
        #expect(try decoder.decode(SubagentContextSlice.self, from: modernSliceData) == modernSlice)

        let stateEvent = AgentSessionEvent(
            sessionID: parentSessionID,
            actorTag: .subAgent(index: 1),
            payload: .subagentStateChanged(state: .sleeping, resetMemory: true)
        )
        let stateEventData = try encoder.encode(stateEvent)
        #expect(try decoder.decode(AgentSessionEvent.self, from: stateEventData) == stateEvent)
    }

    private static func makeSampleContextGraphSnapshot() -> ContextGraphSnapshot {
        let node = ContextGraphNodeDescriptor(
            id: Tokens.sampleNodeID,
            fileStem: Tokens.sampleNodeStem,
            kind: .contract,
            layer: .crossCutting,
            title: Tokens.sampleNodeTitle,
            summaryText: Tokens.sampleNodeSummary,
            markdownBody: Tokens.sampleNodeBody,
            updatedAt: Tokens.sampleNodeDate,
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: Tokens.sampleNodeCanonicalPath,
            relativeDisplayPath: Tokens.sampleNodeRelativePath
        )
        return ContextGraphSnapshot(
            rootIndexNode: node,
            nodesByID: [node.id: node],
            orderedNodes: [node]
        )
    }
}

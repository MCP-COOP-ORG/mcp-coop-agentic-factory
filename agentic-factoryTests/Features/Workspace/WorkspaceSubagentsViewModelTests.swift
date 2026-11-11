//
//  WorkspaceSubagentsViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Модульные тесты Swift Testing для резидентного отряда субагентов в WorkspaceViewModel: иерархический отступ (AC-2), переходы жизненного цикла и счётчик activeCount на [MA] (AC-3), карточка управления и сброс памяти в Sleep (AC-5), одиночная модельная карточка Loop (AC-7), ролевая фильтрация MCP и наследование Harness (AC-9) и изолированное дерево контекста субагентов (AC-10)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Workspace Subagent Squad, Lifecycle, Control Card & Scoped Context Tests (AC-2, AC-3, AC-5, AC-7, AC-9, AC-10)", .serialized)
@MainActor
struct WorkspaceSubagentsViewModelTests {
    private enum TestTokens {
        static let primaryModelUUID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        static let fallbackModelUUID = UUID(uuidString: "66666666-7777-8888-9999-000000000000")!
        static let customSubagentModelUUID = UUID(uuidString: "99999999-8888-7777-6666-555555555555")!

        static let primaryModelTitle = "Claude 3.7 Sonnet"
        static let fallbackModelTitle = "DeepSeek V3"
        static let customSubagentModelTitle = "Qwen 2.5 Coder 32B"
        static let sampleProvider = "OpenRouter"
        static let sampleModelID = "anthropic/claude-3-7-sonnet"

        static let explorerIndex = 1
        static let implementerIndex = 2
        static let reviewerIndex = 3
        static let browserIndex = 4

        static let rootIndentation = 0
        static let subagentIndentation = 1
        static let expectedSquadCount = 5
        static let expectedMainModelTileCount = 3
        static let expectedSubagentModelTileCount = 1
        static let zeroCount = 0
        static let oneWorkingCount = 1
        static let twoWorkingCount = 2

        static let sampleBrief = """
        Audit WorkspaceViewModel+Subagents.swift and verify AC-2..AC-10 invariants.
        Ensure zero magic strings and clean SRP boundaries.
        """
        static let sampleBriefFirstLine = "Audit WorkspaceViewModel+Subagents.swift and verify AC-2..AC-10 invariants."
        static let recommendedNodeID = "contract:runtime-subagent-orchestration"
        static let queriedNodeID = "module:features-workspace"
        static let unresolvedNodeID = "decision:custom-ephemeral-note"
        static let touchedFileReadPath = "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
        static let touchedFileReadName = "WorkspaceViewModel.swift"
        static let touchedFileModifiedPath = "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+Subagents.swift"
        static let touchedFileModifiedName = "WorkspaceViewModel+Subagents.swift"
        static let readFileTokens = 640
        static let modifiedFileTokens = 480
        static let estimatedWindowTokens = 2_450
    }

    // MARK: - 1. Резидентный отряд по умолчанию, иерархический отступ и честные пустые вкладки (AC-2, AC-10)

    @Test("AC-2 & AC-10: Default WorkspaceViewModel boots with [MA] Orchestrator (level 0) and 3 sleeping subagents (level 1) with Context (0) and Telemetry (0)")
    func defaultResidentSquadHierarchyAndSleepingZeroTabs() {
        let viewModel = WorkspaceViewModel()
        let squadAgents = DefaultSystemHarnessProvider.shared.declaredSquadAgents

        #expect(viewModel.availableAgents == squadAgents)
        #expect(viewModel.availableAgents.count == TestTokens.expectedSquadCount)

        let tiles = viewModel.agentTileListState.items
        #expect(tiles.count == TestTokens.expectedSquadCount)

        // 1. Главный агент [MA] Orchestrator: уровень отступа 0, закреплён (.pinnedLocked), activeCount == nil
        let mainTile = tiles[0]
        #expect(mainTile.id == AgentActorTag.mainAgent.id)
        #expect(mainTile.codeBadge == AgentActorTag.mainAgent.bracketedBadge)
        #expect(mainTile.title == "Orchestrator")
        #expect(mainTile.pinMode == .pinnedLocked)
        #expect(mainTile.indentationLevel == TestTokens.rootIndentation)
        #expect(mainTile.topAccessory == .activityRing(activeCount: nil, isSpinning: false))

        // 2. Субагенты [SA-1] Explorer, [SA-2] Implementer, [SA-3] Reviewer, [SA-4] Browser: уровень отступа 1 и аксессуар .subagentLifecycle(.sleeping)
        let expectedSubagents: [(index: Int, title: String)] = [
            (TestTokens.explorerIndex, "Explorer"),
            (TestTokens.implementerIndex, "Implementer"),
            (TestTokens.reviewerIndex, "Reviewer"),
            (TestTokens.browserIndex, "Browser")
        ]

        for (offset, expected) in expectedSubagents.enumerated() {
            let actorTag = AgentActorTag.subAgent(index: expected.index)
            let tile = tiles[offset + 1]
            #expect(tile.id == actorTag.id)
            #expect(tile.codeBadge == actorTag.bracketedBadge)
            #expect(tile.title == expected.title)
            #expect(tile.indentationLevel == TestTokens.subagentIndentation)
            #expect(tile.topAccessory == .subagentLifecycle(.sleeping))
            #expect(tile.isActive == false)
            #expect(viewModel.subagentLifecycleState(for: actorTag) == .sleeping)

            // Пока субагент спит (.sleeping), его вкладки Context и Telemetry честно пусты (0 плиток — AC-2, AC-10)
            let subagentSession = viewModel.session(for: actorTag)
            #expect(subagentSession != nil)
            #expect(subagentSession?.tileListState(for: .context, kind: .context).items.isEmpty == true)
            #expect(subagentSession?.tileListState(for: .telemetry, kind: .telemetry).items.isEmpty == true)
        }

        // У главного агента [MA] на старте Telemetry содержит сводную плашку [SUM], а Context пуст до загрузки графа
        let mainSession = viewModel.session(for: .mainAgent)
        #expect(mainSession?.tileListState(for: .telemetry, kind: .telemetry).items.count == 1)
    }

    // MARK: - 2. Переходы жизненного цикла, живой счётчик activeCount на [MA], Stop и Sleep (AC-3, AC-5)

    @Test("AC-3 & AC-5: Lifecycle transitions update [MA] activeCount badge, support granular Stop vs cascade [MA] Stop, Reset to Sleep, and Switch to [MA]")
    func lifecycleTransitionsStopCascadeAndResetToSleep() {
        let viewModel = WorkspaceViewModel()
        let explorer = AgentActorTag.subAgent(index: TestTokens.explorerIndex)
        let implementer = AgentActorTag.subAgent(index: TestTokens.implementerIndex)
        let reviewer = AgentActorTag.subAgent(index: TestTokens.reviewerIndex)

        var stoppedAgents: [AgentActorTag] = []
        var sleptSubagents: [AgentActorTag] = []
        viewModel.onStopAgentRequested = { stoppedAgents.append($0) }
        viewModel.onPutSubagentToSleepRequested = { sleptSubagents.append($0) }

        // 1. Делегирование параллельных задач Explorer и Implementer: оба переходят в .working, а [MA] показывает activeCount = 2
        viewModel.applySubagentLifecycleStates([
            explorer: .working,
            implementer: .working,
            reviewer: .sleeping
        ])
        #expect(viewModel.workingSubagentCount == TestTokens.twoWorkingCount)

        let tilesDuringParallelWork = viewModel.agentTileListState.items
        let mainTileWorking = tilesDuringParallelWork.first { $0.id == AgentActorTag.mainAgent.id }
        let explorerTileWorking = tilesDuringParallelWork.first { $0.id == explorer.id }
        let implementerTileWorking = tilesDuringParallelWork.first { $0.id == implementer.id }

        #expect(mainTileWorking?.topAccessory == .activityRing(activeCount: TestTokens.twoWorkingCount, isSpinning: false))
        #expect(explorerTileWorking?.topAccessory == .subagentLifecycle(.working))
        #expect(explorerTileWorking?.isActive == true)
        #expect(implementerTileWorking?.topAccessory == .subagentLifecycle(.working))
        #expect(implementerTileWorking?.isActive == true)

        // В состоянии .working вкладка Telemetry субагента активируется (показывает [SUM]), а его рабочий контекст отображается в Context
        let explorerContextSnapshot = SubagentWorkingContextSnapshot(
            activeBrief: TestTokens.sampleBrief,
            recommendedNodeIDs: [TestTokens.recommendedNodeID],
            queriedNodeIDs: [TestTokens.queriedNodeID],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: TestTokens.touchedFileReadPath,
                    wasModified: false,
                    estimatedTokens: TestTokens.readFileTokens
                )
            ],
            estimatedWindowTokens: TestTokens.estimatedWindowTokens
        )
        viewModel.applySubagentWorkingContexts([explorer: explorerContextSnapshot])

        let explorerSession = viewModel.session(for: explorer)
        #expect(explorerSession?.tileListState(for: .context, kind: .context).items.count == 4)
        #expect(explorerSession?.tileListState(for: .telemetry, kind: .telemetry).items.count == 1)

        // 2. Адресная остановка одного субагента (requestStopAgent(explorer)): только Explorer переходит в .stopped, Implementer продолжает работать (activeCount = 1)
        viewModel.requestStopAgent(explorer)
        #expect(stoppedAgents == [explorer])
        #expect(viewModel.subagentLifecycleState(for: explorer) == .stopped)
        #expect(viewModel.subagentLifecycleState(for: implementer) == .working)
        #expect(viewModel.workingSubagentCount == TestTokens.oneWorkingCount)

        let mainTileAfterSingleStop = viewModel.agentTileListState.items.first { $0.id == AgentActorTag.mainAgent.id }
        #expect(mainTileAfterSingleStop?.topAccessory == .activityRing(activeCount: TestTokens.oneWorkingCount, isSpinning: false))

        // 3. Переход Implementer в .standby и Reviewer в .working при активном стриминге [MA], затем каскадная остановка через кнопку Stop в PromptComposerViewModel главного агента
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: true, activeModule: .execution)
        viewModel.applySubagentLifecycleStates([
            explorer: .stopped,
            implementer: .standby,
            reviewer: .working
        ])
        #expect(viewModel.workingSubagentCount == TestTokens.oneWorkingCount)

        viewModel.session(for: .mainAgent)?.promptComposerViewModel.requestStop()
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: false, activeModule: .execution)
        #expect(stoppedAgents == [explorer, .mainAgent])
        #expect(viewModel.subagentLifecycleState(for: reviewer) == .stopped)
        #expect(viewModel.subagentLifecycleState(for: implementer) == .standby)
        #expect(viewModel.workingSubagentCount == TestTokens.zeroCount)

        let mainTileAfterCascadeStop = viewModel.agentTileListState.items.first { $0.id == AgentActorTag.mainAgent.id }
        #expect(mainTileAfterCascadeStop?.topAccessory == .activityRing(activeCount: nil, isSpinning: false))

        // 4. Перевод Explorer в .sleeping (Sleep / Reset Memory): очищает дерево контекста (Context (0)) и телеметрию (Telemetry (0))
        viewModel.selectAgent(explorer)
        #expect(viewModel.selectedAgent == explorer)
        #expect(viewModel.selectedAgentRoleDisplayName == "Explorer")
        #expect(viewModel.selectedSubagentLifecycleState == .stopped)

        viewModel.requestPutSubagentToSleep(explorer)
        #expect(sleptSubagents == [explorer])
        #expect(viewModel.subagentLifecycleState(for: explorer) == .sleeping)
        #expect(viewModel.subagentWorkingContext(for: explorer).isEmpty)
        #expect(explorerSession?.tileListState(for: .context, kind: .context).items.isEmpty == true)
        #expect(explorerSession?.tileListState(for: .telemetry, kind: .telemetry).items.isEmpty == true)

        // 5. Быстрое переключение фокуса обратно на [MA] (Switch to [MA] в карточке управления субагентом — AC-5)
        viewModel.switchSelectionToMainAgent()
        #expect(viewModel.selectedAgent == .mainAgent)
    }

    // MARK: - 3. Одиночная модельная карточка Loop для субагентов vs 3 модуля [MA] (AC-7)

    @Test("AC-7: Pipeline -> Models renders 3 cognitive tiles ([THK], [DEC], [EXC]) for [MA] and a single [LOOP] tile bound to .execution for subagents, seeded from [MA]")
    func subagentSingleLoopModelCardAndChainInheritance() throws {
        let viewModel = WorkspaceViewModel()
        let explorer = AgentActorTag.subAgent(index: TestTokens.explorerIndex)

        // 1. По умолчанию у [MA] 3 плитки моделей ([THK], [DEC], [EXC]), а у каждого субагента — ровно 1 плитка [LOOP], привязанная к ID слота .execution
        let mainModelTiles = viewModel.session(for: .mainAgent)?.tileListState(for: .pipeline, kind: .models).items ?? []
        #expect(mainModelTiles.count == TestTokens.expectedMainModelTileCount)
        #expect(mainModelTiles.map(\.codeBadge) == ["[THK]", "[DEC]", "[EXC]"])

        let explorerModelTiles = viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .models).items ?? []
        #expect(explorerModelTiles.count == TestTokens.expectedSubagentModelTileCount)
        let loopTile = try #require(explorerModelTiles.first)
        #expect(loopTile.id == AgentModelModuleKind.execution.tileID(for: explorer))
        #expect(loopTile.codeBadge == "[LOOP]")
        #expect(loopTile.pinMode == .pinnedLocked)

        // 2. Когда в каталог моделей добавляются модели для [MA], цепочка .execution субагента автоматически засевается из цепочки [MA]
        let primaryModel = LLMModelDescriptor(
            id: TestTokens.primaryModelUUID,
            title: TestTokens.primaryModelTitle,
            provider: TestTokens.sampleProvider,
            modelIdentifier: TestTokens.sampleModelID,
            isDefault: true
        )
        let fallbackModel = LLMModelDescriptor(
            id: TestTokens.fallbackModelUUID,
            title: TestTokens.fallbackModelTitle,
            provider: TestTokens.sampleProvider,
            modelIdentifier: TestTokens.sampleModelID
        )
        let customSubagentModel = LLMModelDescriptor(
            id: TestTokens.customSubagentModelUUID,
            title: TestTokens.customSubagentModelTitle,
            provider: TestTokens.sampleProvider,
            modelIdentifier: TestTokens.sampleModelID
        )

        var catalog = LLMModelCatalogConfiguration(
            models: [primaryModel, fallbackModel, customSubagentModel],
            moduleChainsByAgent: [
                AgentActorTag.mainAgent.code: [
                    AgentModelModuleKind.execution.rawValue: [primaryModel.id, fallbackModel.id]
                ]
            ]
        )
        viewModel.applyModelCatalogConfiguration(catalog)

        let seededExplorerTile = try #require(
            viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .models).items.first
        )
        #expect(seededExplorerTile.title == TestTokens.primaryModelTitle)
        #expect(seededExplorerTile.tags.first?.count == 2)

        // 3. Независимое переопределение модели Loop у конкретного субагента не затрагивает [MA] и других субагентов
        catalog.moduleChainsByAgent[explorer.code] = [
            AgentModelModuleKind.execution.rawValue: [customSubagentModel.id]
        ]
        viewModel.applyModelCatalogConfiguration(catalog)

        let customExplorerTile = try #require(
            viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .models).items.first
        )
        let implementerTile = try #require(
            viewModel.session(for: .subAgent(index: TestTokens.implementerIndex))?.tileListState(for: .pipeline, kind: .models).items.first
        )
        #expect(customExplorerTile.title == TestTokens.customSubagentModelTitle)
        #expect(customExplorerTile.tags.first?.count == 1)
        #expect(implementerTile.title == TestTokens.primaryModelTitle)

        // 4. Во время стриминга субагента спиннер вращается на его единственной карточке [LOOP] и сбрасывается по завершении
        viewModel.applyStreamingState(for: explorer, isStreaming: true, activeModule: .execution)
        let streamingExplorerTile = try #require(
            viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .models).items.first
        )
        #expect(streamingExplorerTile.isActive == true)
        #expect(streamingExplorerTile.topAccessory == .activityRing(activeCount: nil, isSpinning: true))
        #expect(viewModel.subagentLifecycleState(for: explorer) == .working)

        viewModel.applyStreamingState(for: explorer, isStreaming: false, activeModule: .execution)
        let finishedExplorerTile = try #require(
            viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .models).items.first
        )
        #expect(finishedExplorerTile.isActive == false)
        #expect(finishedExplorerTile.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(viewModel.subagentLifecycleState(for: explorer) == .standby)
    }

    // MARK: - 4. Ролевое наследование Harness и независимые переопределения субагентов (AC-9)

    @Test("AC-9: Subagents inherit [MA] disabledHarnessIDs by default, support independent per-subagent Harness overrides, and enforce mcpAccessPolicy == .none")
    func subagentHarnessInheritanceAndIndependentOverride() throws {
        let viewModel = WorkspaceViewModel()
        let sampleCatalog = WorkspaceSampleTileCatalog.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(sampleCatalog)

        let explorer = AgentActorTag.subAgent(index: TestTokens.explorerIndex)
        let implementer = AgentActorTag.subAgent(index: TestTokens.implementerIndex)

        // 1. Изначально у всех 4 агентов отряда включены все сущности: [Skills: 2, Rules: 1, Hooks: 5, MCP: 2]
        let browserActor = AgentActorTag.subAgent(index: TestTokens.browserIndex)
        for tile in viewModel.agentTileListState.items {
            if tile.id == browserActor.id {
                #expect(tile.tags.map(\.count) == [2, 1, 5, 0])
            } else {
                #expect(tile.tags.map(\.count) == [2, 1, 5, 2])
            }
        }

        // 2. Отключаем один хук у [MA]: пока у субагентов нет собственных переопределений, они наследуют отключённый хук от [MA]
        let harnessHooksColumn = WorkspaceTopColumnDescriptor(index: 0, tab: .harness, kind: .hooks)
        let hookToDisableOnMain = try #require(
            viewModel.session(for: .mainAgent)?.tileListState(for: .harness, kind: .hooks).items.first
        )
        viewModel.handleColumnTileTopAccessoryTap(hookToDisableOnMain, in: harnessHooksColumn)

        #expect(viewModel.disabledHarnessIDs(for: .mainAgent).contains(hookToDisableOnMain.id))
        #expect(viewModel.disabledHarnessIDs(for: explorer).contains(hookToDisableOnMain.id))
        #expect(viewModel.session(for: explorer)?.tileListState(for: .pipeline, kind: .hooks).items.count == 4)

        let tilesAfterMainToggle = viewModel.agentTileListState.items
        let mainTileAfterToggle = try #require(tilesAfterMainToggle.first { $0.id == AgentActorTag.mainAgent.id })
        let explorerTileInherited = try #require(tilesAfterMainToggle.first { $0.id == explorer.id })
        #expect(mainTileAfterToggle.tags.map(\.count) == [2, 1, 4, 2])
        #expect(explorerTileInherited.tags.map(\.count) == [2, 1, 4, 2])

        // 3. Переключаемся на Explorer и явно включаем этот хук обратно только для Explorer (независимый override субагента)
        viewModel.selectAgent(explorer)
        let explorerHookTile = try #require(
            viewModel.activeSession.tileListState(for: .harness, kind: .hooks).items.first { $0.id == hookToDisableOnMain.id }
        )
        viewModel.handleColumnTileTopAccessoryTap(explorerHookTile, in: harnessHooksColumn)

        #expect(!viewModel.disabledHarnessIDs(for: explorer).contains(hookToDisableOnMain.id))
        #expect(viewModel.disabledHarnessIDs(for: .mainAgent).contains(hookToDisableOnMain.id))
        #expect(viewModel.disabledHarnessIDs(for: implementer).contains(hookToDisableOnMain.id))

        let tilesAfterExplorerOverride = viewModel.agentTileListState.items
        let explorerTileOverridden = try #require(tilesAfterExplorerOverride.first { $0.id == explorer.id })
        let implementerTileStillInherited = try #require(tilesAfterExplorerOverride.first { $0.id == implementer.id })
        #expect(explorerTileOverridden.tags.map(\.count) == [2, 1, 5, 2])
        #expect(implementerTileStillInherited.tags.map(\.count) == [2, 1, 4, 2])

        // 4. При политике mcpAccessPolicy == .none колонки MCP в Harness и Pipeline полностью скрывают MCP-плитки (AC-9)
        let reviewer = AgentActorTag.subAgent(index: TestTokens.reviewerIndex)
        let reviewerSession = try #require(viewModel.session(for: reviewer))
        reviewerSession.applyHarnessCatalog(sampleCatalog, disabledHarnessIDs: [], mcpAccessPolicy: .none)
        #expect(reviewerSession.tileListState(for: .harness, kind: .mcp).items.isEmpty)
        #expect(reviewerSession.tileListState(for: .pipeline, kind: .mcp).items.isEmpty)
        #expect(reviewerSession.tileListState(for: .harness, kind: .hooks).items.count == 5)
    }

    // MARK: - 5. Изолированное дерево контекста субагента ([BRIEF] + узлы .context/ + [FILE] — AC-10)

    @Test("AC-10: WorkspaceSubagentContextTileBuilder returns empty for .sleeping and builds Level 0 [BRIEF] + Level 1 .context/ nodes and touched [FILE] tiles for active states")
    func subagentContextTileBuilderHierarchyAndResolution() {
        let explorer = AgentActorTag.subAgent(index: TestTokens.explorerIndex)
        let contractNode = ContextGraphNodeDescriptor(
            id: TestTokens.recommendedNodeID,
            fileStem: "con-runtime-subagent-orchestration",
            kind: .contract,
            layer: .core,
            title: "Subagent Orchestration Contract",
            summaryText: "Canonical contract for resident subagent squad.",
            markdownBody: "# Contract",
            updatedAt: "2026-11-11",
            tags: ["subagents"],
            sourceFiles: [TestTokens.touchedFileModifiedPath],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/con-runtime-subagent-orchestration.md",
            relativeDisplayPath: ".context/entities/contracts/con-runtime-subagent-orchestration.md",
            markdownTokens: 920,
            querySliceTokens: 1_350
        )
        let moduleNode = ContextGraphNodeDescriptor(
            id: TestTokens.queriedNodeID,
            fileStem: "mod-features-workspace",
            kind: .module,
            layer: .features,
            title: "Workspace Feature Module",
            summaryText: "Workspace UI and ViewModels.",
            markdownBody: "# Module",
            updatedAt: "2026-11-11",
            tags: ["workspace"],
            sourceFiles: [TestTokens.touchedFileReadPath],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/mod-features-workspace.md",
            relativeDisplayPath: ".context/entities/modules/mod-features-workspace.md",
            markdownTokens: 610,
            querySliceTokens: 980
        )
        let contextGraph = ContextGraphSnapshot(
            rootIndexNode: nil,
            nodesByID: [TestTokens.recommendedNodeID: contractNode, TestTokens.queriedNodeID: moduleNode],
            orderedNodes: [contractNode, moduleNode],
            systemPromptIndexTokens: 100,
            indexMarkdownTokens: 200,
            totalMarkdownTokens: 1_530
        )
        let workingSnapshot = SubagentWorkingContextSnapshot(
            activeBrief: TestTokens.sampleBrief,
            recommendedNodeIDs: [TestTokens.recommendedNodeID],
            queriedNodeIDs: [TestTokens.recommendedNodeID, TestTokens.queriedNodeID, TestTokens.unresolvedNodeID],
            touchedFiles: [
                SubagentTouchedFileEntry(relativePath: TestTokens.touchedFileReadPath, wasModified: false, estimatedTokens: TestTokens.readFileTokens),
                SubagentTouchedFileEntry(relativePath: TestTokens.touchedFileModifiedPath, wasModified: true, estimatedTokens: TestTokens.modifiedFileTokens)
            ],
            estimatedWindowTokens: TestTokens.estimatedWindowTokens
        )

        #expect(
            WorkspaceSubagentContextTileBuilder.buildTiles(
                actorTag: explorer,
                lifecycleState: .sleeping,
                snapshot: workingSnapshot,
                contextGraphSnapshot: contextGraph
            ).isEmpty
        )

        for activeState in [SubagentLifecycleState.working, .standby, .stopped] {
            let tiles = WorkspaceSubagentContextTileBuilder.buildTiles(
                actorTag: explorer,
                lifecycleState: activeState,
                snapshot: workingSnapshot,
                contextGraphSnapshot: contextGraph
            )
            #expect(tiles.count == 6)
            #expect(tiles.allSatisfy { $0.kind == .context })
            #expect(tiles[0].codeBadge == "[BRIEF]")
            #expect(tiles[0].title == TestTokens.sampleBriefFirstLine)
            #expect(tiles[0].pinMode == .pinnedLocked)
            #expect(tiles[0].indentationLevel == TestTokens.rootIndentation)
            #expect(tiles[0].infoTooltip?.contains(TestTokens.sampleBrief) == true)
            #expect(WorkspaceSubagentContextTileBuilder.decodeTarget(from: tiles[0].id) == .brief)
            #expect(Array(tiles.dropFirst()).allSatisfy { $0.indentationLevel == TestTokens.subagentIndentation })
            #expect(tiles[1].codeBadge == "[CON]" && tiles[1].title == contractNode.title)
            #expect(WorkspaceSubagentContextTileBuilder.decodeTarget(from: tiles[1].id) == .contextNode(contractNode.id))
            #expect(tiles[2].codeBadge == "[MOD]" && tiles[2].title == moduleNode.title)
            #expect(tiles[3].title == TestTokens.unresolvedNodeID)
            #expect(tiles[4].codeBadge == "[FILE]" && tiles[4].title == TestTokens.touchedFileReadName)
            #expect(tiles[4].tags.first?.label == AppStrings.workspaceSubagentFileReadTag)
            #expect(WorkspaceSubagentContextTileBuilder.decodeTarget(from: tiles[4].id) == .workspaceFile(TestTokens.touchedFileReadPath))
            #expect(tiles[5].codeBadge == "[FILE]" && tiles[5].title == TestTokens.touchedFileModifiedName)
            #expect(tiles[5].tags.first?.label == AppStrings.workspaceSubagentFileModifiedTag)
        }
    }
}

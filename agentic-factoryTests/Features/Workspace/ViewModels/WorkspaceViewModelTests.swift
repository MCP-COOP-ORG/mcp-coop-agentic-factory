//
//  WorkspaceViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace/ViewModels
//  Модульные тесты WorkspaceViewModel и InfoTileListState: заголовок Workspace/Agents, переключатель вкладок (Pipeline / Harness / Context), сплит 70%/30%, 30%/70%, 250pt Agents без разделителя, переменные и дескрипторы колонок (0...5), 4 агента ([MA], [SA-1], [SA-2], [SA-3]), 5 хуков, правило isActive только для агентов, канонические бейджи моделей ([Decision], [Thinking], [Light]) и стейт-машина плиток (Pin / Locked / Activity Promotion / Drag-and-Drop Freeze)
//

import CoreGraphics
import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceViewModel Tests", .serialized)
@MainActor
struct WorkspaceViewModelTests {
    private static let sampleGitProjectPath = "/tmp/mcp-coop-git-project"
    private static let sampleGitWorktreePath = "/tmp/mcp-coop-worktrees/session-MA"
    private static let sampleNonGitFolderName = "design-assets-folder"
    private static let sampleNonGitProjectPath = "/tmp/\(sampleNonGitFolderName)"
    private static let sampleScratchRootPath = "/tmp/mcp-coop-scratch-session"
    private static let singleProjectCount = 1

    @Test("Returns persistent localized Workspace and Agents titles while keeping Pipeline, Harness, and Context column titles non-translatable")
    func persistentWorkspaceAndAgentsTitlesAndNonTranslatableColumnHeaders() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = WorkspaceViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.title == "Workspace")
        #expect(viewModel.agentsHeaderTitle == "Agents")
        #expect(WorkspaceTopColumnKind.hooks.headerTitle == "Hooks")
        #expect(WorkspaceTopColumnKind.mcp.headerTitle == "MCP")
        #expect(WorkspaceTopColumnKind.models.headerTitle == "Models")
        #expect(WorkspaceTopColumnKind.rulesAndSkills.headerTitle == "Rules / Skills")
        #expect(WorkspaceTopColumnKind.context.headerTitle == "Context")
        #expect(WorkspaceTopColumnKind.telemetry.headerTitle == "Telemetry")

        languageManager.currentLanguage = .russian
        #expect(viewModel.title == "Рабочая область")
        #expect(viewModel.agentsHeaderTitle == "Агенты")
        // Заголовки колонок в Pipeline, Harness, Context и Telemetry являются непереводимыми техническими терминами
        #expect(WorkspaceTopColumnKind.hooks.headerTitle == "Hooks")
        #expect(WorkspaceTopColumnKind.mcp.headerTitle == "MCP")
        #expect(WorkspaceTopColumnKind.models.headerTitle == "Models")
        #expect(WorkspaceTopColumnKind.rulesAndSkills.headerTitle == "Rules / Skills")
        #expect(WorkspaceTopColumnKind.context.headerTitle == "Context")
        #expect(WorkspaceTopColumnKind.telemetry.headerTitle == "Telemetry")
    }

    @Test("Initializes with Pipeline, Harness, Context, Telemetry tabs, icons via AppSegmentedTabItem witness, column descriptors (Pipeline: Hooks/MCP/Models, Harness: Rules & Skills/MCP/Hooks, Context: Context, Telemetry: Telemetry), and defaults to Pipeline")
    func defaultTabsAndInitialSelection() {
        let viewModel = WorkspaceViewModel()

        #expect(viewModel.availableTabs == [.pipeline, .harness, .context, .telemetry])
        #expect(viewModel.selectedTab == .pipeline)
        #expect(WorkspaceTopTab.pipeline.title == "Pipeline")
        #expect(WorkspaceTopTab.harness.title == "Harness")
        #expect(WorkspaceTopTab.context.title == "Context")
        #expect(WorkspaceTopTab.telemetry.title == "Telemetry")
        #expect(WorkspaceTopTab.pipeline.systemImage == AppSymbols.tabPipeline)
        #expect(WorkspaceTopTab.harness.systemImage == AppSymbols.tabHarness)
        #expect(WorkspaceTopTab.context.systemImage == AppSymbols.tabContext)
        #expect(WorkspaceTopTab.telemetry.systemImage == AppSymbols.tabTelemetry)

        // Проверка через протокольный witness AppSegmentedTabItem (исключает возврат дефолтного nil)
        let segmentedItems: [any AppSegmentedTabItem] = WorkspaceTopTab.allCases
        #expect(segmentedItems.map(\.systemImage) == [
            AppSymbols.tabPipeline,
            AppSymbols.tabHarness,
            AppSymbols.tabContext,
            AppSymbols.tabTelemetry
        ])

        #expect(WorkspaceTopTab.pipeline.accessibilityID == AppAccessibilityIDs.workspaceTabPipeline)
        #expect(WorkspaceTopTab.harness.accessibilityID == AppAccessibilityIDs.workspaceTabHarness)
        #expect(WorkspaceTopTab.context.accessibilityID == AppAccessibilityIDs.workspaceTabContext)
        #expect(WorkspaceTopTab.telemetry.accessibilityID == AppAccessibilityIDs.workspaceTabTelemetry)

        // Канонические виды колонок для каждой секции верхней области Workspace
        #expect(WorkspaceTopTab.pipeline.defaultColumnKinds == [.hooks, .mcp, .models])
        #expect(WorkspaceTopTab.harness.defaultColumnKinds == [.rulesAndSkills, .mcp, .hooks])
        #expect(WorkspaceTopTab.context.defaultColumnKinds == [.context])
        #expect(WorkspaceTopTab.telemetry.defaultColumnKinds == [.telemetry])

        // Переменные количества колонок по умолчанию: pipelineColumnCount = 3, harnessColumnCount = 3, contextColumnCount = 1, telemetryColumnCount = 1
        #expect(viewModel.pipelineColumnCount == 3)
        #expect(viewModel.harnessColumnCount == 3)
        #expect(viewModel.contextColumnCount == 1)
        #expect(viewModel.telemetryColumnCount == 1)
        #expect(viewModel.activeTopColumnCount == 3)

        let pipelineColumns = viewModel.columns(for: .pipeline)
        #expect(pipelineColumns.map(\.kind) == [.hooks, .mcp, .models])
        #expect(pipelineColumns.map(\.headerTitle) == ["Hooks", "MCP", "Models"])
        #expect(pipelineColumns.map(\.headerSystemImage) == [
            AppSymbols.workspaceColumnHooks,
            AppSymbols.workspaceColumnMCP,
            AppSymbols.workspaceColumnModels
        ])

        let harnessColumns = viewModel.columns(for: .harness)
        #expect(harnessColumns.map(\.kind) == [.rulesAndSkills, .mcp, .hooks])
        #expect(harnessColumns.map(\.headerTitle) == ["Rules / Skills", "MCP", "Hooks"])
        #expect(harnessColumns.map(\.headerSystemImage) == [
            AppSymbols.workspaceColumnRulesAndSkills,
            AppSymbols.workspaceColumnMCP,
            AppSymbols.workspaceColumnHooks
        ])

        let contextColumns = viewModel.columns(for: .context)
        #expect(contextColumns.map(\.kind) == [.context])
        #expect(contextColumns.map(\.headerTitle) == ["Context"])
        #expect(contextColumns.map(\.headerSystemImage) == [AppSymbols.workspaceColumnContext])

        let telemetryColumns = viewModel.columns(for: .telemetry)
        #expect(telemetryColumns.map(\.kind) == [.telemetry])
        #expect(telemetryColumns.map(\.headerTitle) == ["Telemetry"])
        #expect(telemetryColumns.map(\.headerSystemImage) == [AppSymbols.workspaceColumnTelemetry])
    }

    @Test("Switches selected tab and triggers onTabSelected callback only when tab changes")
    func tabSelectionAndCallback() {
        var callbackHistory: [WorkspaceTopTab] = []
        let viewModel = WorkspaceViewModel(onTabSelected: { selectedTab in
            callbackHistory.append(selectedTab)
        })

        // Повторный выбор текущей вкладки (.pipeline) не должен вызывать колбэк
        viewModel.selectTab(.pipeline)
        #expect(viewModel.selectedTab == .pipeline)
        #expect(callbackHistory.isEmpty)

        // Переключение на .harness (3 колонки), .context (1 колонка) и .telemetry (1 колонка) обновляет состояние и вызывает колбэк
        viewModel.selectTab(.harness)
        #expect(viewModel.selectedTab == .harness)
        #expect(viewModel.activeTopColumnCount == 3)
        #expect(viewModel.activeTopColumns.map(\.kind) == [.rulesAndSkills, .mcp, .hooks])
        #expect(callbackHistory == [.harness])

        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .context)
        #expect(viewModel.activeTopColumnCount == 1)
        #expect(viewModel.activeTopColumns.map(\.kind) == [.context])
        #expect(callbackHistory == [.harness, .context])

        viewModel.selectTab(.telemetry)
        #expect(viewModel.selectedTab == .telemetry)
        #expect(viewModel.activeTopColumnCount == 1)
        #expect(viewModel.activeTopColumns.map(\.kind) == [.telemetry])
        #expect(callbackHistory == [.harness, .context, .telemetry])
    }

    @Test("Reconfigures available tabs and falls back to first available tab when active tab is removed")
    func configureAvailableTabs() {
        var callbackHistory: [WorkspaceTopTab] = []
        let viewModel = WorkspaceViewModel(
            initialTab: .context,
            onTabSelected: { selectedTab in
                callbackHistory.append(selectedTab)
            }
        )

        #expect(viewModel.selectedTab == .context)

        // Если выбранная вкладка отсутствует в новом наборе, сбрасывается на первую и вызывает колбэк
        viewModel.configureTabs([.pipeline, .harness])
        #expect(viewModel.availableTabs == [.pipeline, .harness])
        #expect(viewModel.selectedTab == .pipeline)
        #expect(callbackHistory == [.pipeline])

        // Выбор вкладки вне availableTabs игнорируется
        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .pipeline)
    }

    @Test("Remembers last selected tab per agent in memory across sample agents squad ([MA], [SA-1], [SA-2], [SA-3]) while defaulting all agents to Pipeline on launch")
    func perAgentTabMemoryAndDividerBadge() {
        var selectedAgentHistory: [AgentActorTag] = []
        let viewModel = WorkspaceViewModel(
            availableAgents: AgentActorTag.sampleMultiAgentSquad,
            onAgentSelected: { agent in
                selectedAgentHistory.append(agent)
            }
        )

        // На старте активен [MA], доступно 4 агента ([MA], [SA-1], [SA-2], [SA-3]), у всех открыта первая вкладка .pipeline
        #expect(viewModel.availableAgents == AgentActorTag.sampleMultiAgentSquad)
        #expect(viewModel.agentTileListState.items.map(\.codeBadge) == ["[MA]", "[SA-1]", "[SA-2]", "[SA-3]"])
        #expect(viewModel.agentTileListState.items.map(\.title) == ["Orchestrator", "Explorer", "Implementer", "Reviewer"])
        #expect(viewModel.selectedAgent == .mainAgent)
        #expect(viewModel.activeAgentBadge == "[MA]")
        #expect(viewModel.selectedTab == .pipeline)

        // Меняем вкладку у [MA] на .harness (3 колонки)
        viewModel.selectTab(.harness)
        #expect(viewModel.selectedTab == .harness)
        #expect(viewModel.activeTopColumnCount == 3)

        // Переключаемся на [SA-1]: у него по умолчанию открыт .pipeline (3 колонки), а бейдж разделителя = [SA-1]
        viewModel.selectAgent(.subAgent(index: 1))
        #expect(viewModel.selectedAgent == .subAgent(index: 1))
        #expect(viewModel.activeAgentBadge == "[SA-1]")
        #expect(viewModel.selectedTab == .pipeline)
        #expect(viewModel.activeTopColumnCount == 3)
        #expect(selectedAgentHistory == [.subAgent(index: 1)])

        // Меняем вкладку у [SA-1] на .context (1 колонка)
        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .context)
        #expect(viewModel.activeTopColumnCount == 1)

        // Переключаемся на [SA-2] и [SA-3]: у них по-прежнему открыт дефолтный .pipeline
        viewModel.selectAgent(.subAgent(index: 2))
        #expect(viewModel.activeAgentBadge == "[SA-2]")
        #expect(viewModel.selectedTab == .pipeline)

        viewModel.selectAgent(.subAgent(index: 3))
        #expect(viewModel.activeAgentBadge == "[SA-3]")
        #expect(viewModel.selectedTab == .pipeline)

        // Возвращаемся на [MA]: восстанавливается его вкладка .harness
        viewModel.selectAgent(.mainAgent)
        #expect(viewModel.activeAgentBadge == "[MA]")
        #expect(viewModel.selectedTab == .harness)
        #expect(viewModel.activeTopColumnCount == 3)

        // Возвращаемся на [SA-1]: восстанавливается его вкладка .context
        viewModel.selectAgent(.subAgent(index: 1))
        #expect(viewModel.activeAgentBadge == "[SA-1]")
        #expect(viewModel.selectedTab == .context)
        #expect(viewModel.activeTopColumnCount == 1)
    }

    @Test("Enforces domain rules on default InfoTileEntity catalogs: default resident squad ([MA] + 3 subagents), lifecycle accessories, 5 Hooks tiles, only Agents can be isActive, Models have [THK]/[DEC]/[EXC] badges without Orchestration tag, and category columns omit redundant code badges")
    func defaultTileCatalogDomainInvariants() {
        let viewModel = WorkspaceViewModel()

        // 1. В колонке Agents по умолчанию резидентный отряд из 4 агентов: [MA] Orchestrator (уровень 0) + [SA-1] Explorer, [SA-2] Implementer, [SA-3] Reviewer (уровень 1, .sleeping) (AC-1, AC-2, AC-3, AC-4, AC-7)
        let agentTiles = viewModel.agentTileListState.items
        #expect(agentTiles.count == DefaultSystemHarnessProvider.shared.declaredSquadAgents.count)
        #expect(agentTiles.allSatisfy { $0.kind == .agent })
        #expect(agentTiles[0].codeBadge == AgentActorTag.mainAgent.bracketedBadge)
        #expect(agentTiles[0].title == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(agentTiles[0].pinMode == .pinnedLocked)
        #expect(agentTiles[0].isActive == true)
        #expect(agentTiles[0].indentationLevel == 0)
        #expect(agentTiles[0].topAccessory == .activityRing(activeCount: nil, isSpinning: false))
        #expect(agentTiles[0].tags.map(\.category) == [.skills, .rules, .hooks, .mcp])
        #expect(agentTiles[0].tags.allSatisfy { $0.count == 0 && $0.detailItems.isEmpty })
        #expect(agentTiles[0].infoTooltip?.contains(AgentActorTag.defaultMainAgentRoleTitle) == true)

        // Проверяем, что субагенты отряда по умолчанию имеют отступ 1 и аксессуар .subagentLifecycle(.sleeping), а [MA] показывает activeCount == nil пока никто не работает (AC-2, AC-3)
        let squadViewModel = WorkspaceViewModel(availableAgents: AgentActorTag.sampleMultiAgentSquad)
        let squadTiles = squadViewModel.agentTileListState.items
        #expect(squadTiles.count == AgentActorTag.sampleMultiAgentSquad.count)
        #expect(squadTiles[0].codeBadge == AgentActorTag.mainAgent.bracketedBadge)
        #expect(squadTiles[0].topAccessory == .activityRing(activeCount: nil, isSpinning: false))
        #expect(squadTiles[1].codeBadge == AgentActorTag.subAgent(index: 1).bracketedBadge)
        #expect(squadTiles[1].isActive == false)
        #expect(squadTiles[1].indentationLevel == 1)
        #expect(squadTiles[1].topAccessory == .subagentLifecycle(.sleeping))
        #expect(squadTiles[2].codeBadge == AgentActorTag.subAgent(index: 2).bracketedBadge)
        #expect(squadTiles[2].isActive == false)
        #expect(squadTiles[2].indentationLevel == 1)
        #expect(squadTiles[2].topAccessory == .subagentLifecycle(.sleeping))
        #expect(squadTiles[3].codeBadge == AgentActorTag.subAgent(index: 3).bracketedBadge)
        #expect(squadTiles[3].isActive == false)
        #expect(squadTiles[3].indentationLevel == 1)
        #expect(squadTiles[3].topAccessory == .subagentLifecycle(.sleeping))

        // 2. В правой части (Pipeline / Harness / Context) ни одна плитка не может иметь isActive == true
        let session = viewModel.activeSession
        for tab in WorkspaceTopTab.allCases {
            for kind in tab.defaultColumnKinds {
                let tiles = session.tileListState(for: tab, kind: kind).items
                #expect(tiles.allSatisfy { !$0.isActive })
            }
        }

        // 3. До вызова applyHarnessCatalog колонки Hooks, MCP и Rules/Skills честно пусты (0 элементов — Honest Runtime AC-1)
        let initialPipelineHooks = session.tileListState(for: .pipeline, kind: .hooks).items
        let initialHarnessHooks = session.tileListState(for: .harness, kind: .hooks).items
        let initialPipelineMCP = session.tileListState(for: .pipeline, kind: .mcp).items
        let initialHarnessMCP = session.tileListState(for: .harness, kind: .mcp).items
        let initialHarnessRulesAndSkills = session.tileListState(for: .harness, kind: .rulesAndSkills).items
        #expect(initialPipelineHooks.isEmpty)
        #expect(initialHarnessHooks.isEmpty)
        #expect(initialPipelineMCP.isEmpty)
        #expect(initialHarnessMCP.isEmpty)
        #expect(initialHarnessRulesAndSkills.isEmpty)

        // Применяем обнаруженный слепок каталога харнеса WorkspaceSampleTileCatalog.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(WorkspaceSampleTileCatalog.makeSampleHarnessCatalog())
        let pipelineHooks = session.tileListState(for: .pipeline, kind: .hooks).items
        let harnessHooks = session.tileListState(for: .harness, kind: .hooks).items
        #expect(pipelineHooks.count == 5)
        #expect(harnessHooks.count == 5)
        #expect(pipelineHooks.allSatisfy { $0.codeBadge == nil })
        #expect(harnessHooks.allSatisfy { $0.codeBadge == nil })

        let updatedAgentTiles = viewModel.agentTileListState.items
        #expect(updatedAgentTiles[0].tags.map(\.category) == [.skills, .rules, .hooks, .mcp])
        #expect(updatedAgentTiles[0].tags.map(\.count) == [2, 1, 5, 2])

        // 4. В колонке Models бейджи строго [THK], [DEC], [EXC], причём [THK] закреплён наверху (.pinnedLocked), а чип второй строки имеет категорию .models
        let modelTiles = session.tileListState(for: .pipeline, kind: .models).items
        #expect(modelTiles.map(\.codeBadge) == ["[THK]", "[DEC]", "[EXC]"])
        #expect(modelTiles[0].pinMode == .pinnedLocked)
        #expect(modelTiles[1].pinMode == .configurable(isPinned: false))
        #expect(modelTiles[2].pinMode == .configurable(isPinned: false))
        for modelTile in modelTiles {
            #expect(modelTile.tags.count == 1)
            #expect(modelTile.tags.first?.category == .models)
        }
    }

    @Test("Assigns tile kinds per column, assigns checkmark in Harness, activityRing in Pipeline Hooks/MCP, plus in Models/Context, and verifies leading scope tags")
    func tileKindsAndAddAccessoriesPerColumn() {
        let viewModel = WorkspaceViewModel()
        viewModel.applyHarnessCatalog(WorkspaceSampleTileCatalog.makeSampleHarnessCatalog())
        let session = viewModel.activeSession
        let expectedKinds: [(WorkspaceTopTab, WorkspaceTopColumnKind, InfoTileKind)] = [
            (.pipeline, .hooks, .hook),
            (.pipeline, .mcp, .mcp),
            (.pipeline, .models, .model),
            (.harness, .rulesAndSkills, .skill),
            (.harness, .mcp, .mcp),
            (.harness, .hooks, .hook)
        ]

        // Колонка Context до применения слепка ContextGraphSnapshot честно пуста (Honest Runtime AC-1)
        #expect(session.tileListState(for: .context, kind: .context).items.isEmpty)

        for (tab, column, expectedKind) in expectedKinds {
            let tiles = session.tileListState(for: tab, kind: column).items
            #expect(!tiles.isEmpty)
            for tile in tiles {
                #expect(tile.kind == expectedKind)
                if tab == .harness {
                    #expect(tile.topAccessory == .icon(systemName: AppSymbols.checkmark))
                    #expect(tile.tags.first?.category == .scopeLocal || tile.tags.first?.category == .scopeGlobal)
                } else if tab == .pipeline && (column == .hooks || column == .mcp) {
                    #expect(tile.topAccessory == .activityRing(activeCount: nil, isSpinning: false))
                    #expect(tile.tags.first?.category == .scopeLocal || tile.tags.first?.category == .scopeGlobal)
                } else {
                    #expect(tile.topAccessory == .icon(systemName: AppSymbols.plus))
                }
                #expect(Set(tile.tags.map(\.id)).count == tile.tags.count)
                #expect(tile.tags.allSatisfy { $0.id == $0.category.rawValue })
            }
        }
    }

    @Test("AC-5, AC-6, AC-7, AC-8: Toggles harness entity binding (checkmark <-> +), filters Pipeline columns, updates 4 [MA] badges, and persists disabledHarnessIDsByAgent in snapshot")
    func harnessBindingToggleAndSnapshotPersistence() throws {
        let viewModel = WorkspaceViewModel()
        let sampleCatalog = WorkspaceSampleTileCatalog.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(sampleCatalog)

        // Изначально все сущности включены: бейджи [MA] равны [2, 1, 5, 2] (Skills (2), Rules (1), Hooks (5), MCP (2))
        let initialAgentTiles = viewModel.agentTileListState.items
        #expect(initialAgentTiles[0].tags.map(\.category) == [.skills, .rules, .hooks, .mcp])
        #expect(initialAgentTiles[0].tags.map(\.count) == [2, 1, 5, 2])
        #expect(viewModel.activeSession.tileListState(for: .pipeline, kind: .hooks).items.count == 5)
        #expect(viewModel.activeSession.tileListState(for: .pipeline, kind: .mcp).items.count == 2)

        let harnessHooksColumn = WorkspaceTopColumnDescriptor(index: 0, tab: .harness, kind: .hooks)
        let harnessMCPColumn = WorkspaceTopColumnDescriptor(index: 1, tab: .harness, kind: .mcp)
        let harnessRulesSkillsColumn = WorkspaceTopColumnDescriptor(index: 2, tab: .harness, kind: .rulesAndSkills)

        let hookTileToToggle = try #require(viewModel.activeSession.tileListState(for: .harness, kind: .hooks).items.first)
        let mcpTileToToggle = try #require(viewModel.activeSession.tileListState(for: .harness, kind: .mcp).items.first)
        let expectedSkillBadge = InfoTileSyntaxTokens.formatBracketedCode(HarnessTokens.skillCodeBadge)
        let rulesSkillsItems = viewModel.activeSession.tileListState(for: .harness, kind: .rulesAndSkills).items
        let skillTileToToggle = try #require(rulesSkillsItems.first(where: { $0.codeBadge == expectedSkillBadge }))

        // Кликаем по верхнему слоту плитки (checkmark -> +) для хука, MCP и скилла
        viewModel.handleColumnTileTopAccessoryTap(hookTileToToggle, in: harnessHooksColumn)
        viewModel.handleColumnTileTopAccessoryTap(mcpTileToToggle, in: harnessMCPColumn)
        viewModel.handleColumnTileTopAccessoryTap(skillTileToToggle, in: harnessRulesSkillsColumn)

        // 1. Проверяем, что в Harness их иконка переключилась на AppSymbols.plus
        let updatedHarnessHooks = viewModel.activeSession.tileListState(for: .harness, kind: .hooks).items
        let updatedHarnessMCP = viewModel.activeSession.tileListState(for: .harness, kind: .mcp).items
        let updatedHarnessRulesSkills = viewModel.activeSession.tileListState(for: .harness, kind: .rulesAndSkills).items

        let toggledHookHarness = try #require(updatedHarnessHooks.first(where: { $0.id == hookTileToToggle.id }))
        let toggledMCPHarness = try #require(updatedHarnessMCP.first(where: { $0.id == mcpTileToToggle.id }))
        let toggledSkillHarness = try #require(updatedHarnessRulesSkills.first(where: { $0.id == skillTileToToggle.id }))

        #expect(toggledHookHarness.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(toggledMCPHarness.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(toggledSkillHarness.topAccessory == .icon(systemName: AppSymbols.plus))

        // 2. Проверяем, что отключённые хук и MCP исчезли из Pipeline (Hooks: 4, MCP: 1)
        let updatedPipelineHooks = viewModel.activeSession.tileListState(for: .pipeline, kind: .hooks).items
        let updatedPipelineMCP = viewModel.activeSession.tileListState(for: .pipeline, kind: .mcp).items
        #expect(updatedPipelineHooks.count == 4)
        #expect(!updatedPipelineHooks.contains(where: { $0.id == hookTileToToggle.id }))
        #expect(updatedPipelineMCP.count == 1)
        #expect(!updatedPipelineMCP.contains(where: { $0.id == mcpTileToToggle.id }))

        // 3. Проверяем, что 4 бейджа [MA] уменьшились до [1, 1, 4, 1] (Skills (1), Rules (1), Hooks (4), MCP (1))
        let updatedAgentTiles = viewModel.agentTileListState.items
        #expect(updatedAgentTiles[0].tags.map(\.count) == [1, 1, 4, 1])

        // 4. Проверяем персистентность: сохраняем слепок SessionWorkspaceSnapshot и восстанавливаем в новом WorkspaceViewModel
        let snapshot = viewModel.makeWorkspaceSnapshot()
        let disabledIDs = try #require(snapshot.disabledHarnessIDsByAgent?[AgentActorTag.mainAgent.code])
        #expect(disabledIDs.count == 3)
        #expect(disabledIDs.contains(hookTileToToggle.id))
        #expect(disabledIDs.contains(mcpTileToToggle.id))
        #expect(disabledIDs.contains(skillTileToToggle.id))

        let restoredViewModel = WorkspaceViewModel()
        restoredViewModel.applyWorkspaceSnapshot(snapshot)
        restoredViewModel.applyHarnessCatalog(sampleCatalog)

        let restoredAgentTiles = restoredViewModel.agentTileListState.items
        #expect(restoredAgentTiles[0].tags.map(\.count) == [1, 1, 4, 1])

        let restoredPipelineHooks = restoredViewModel.activeSession.tileListState(for: .pipeline, kind: .hooks).items
        let restoredPipelineMCP = restoredViewModel.activeSession.tileListState(for: .pipeline, kind: .mcp).items
        #expect(restoredPipelineHooks.count == 4)
        #expect(!restoredPipelineHooks.contains(where: { $0.id == hookTileToToggle.id }))
        #expect(restoredPipelineMCP.count == 1)
        #expect(!restoredPipelineMCP.contains(where: { $0.id == mcpTileToToggle.id }))

        let restoredHarnessHooks = restoredViewModel.activeSession.tileListState(for: .harness, kind: .hooks).items
        let restoredHarnessMCP = restoredViewModel.activeSession.tileListState(for: .harness, kind: .mcp).items
        let restoredHarnessRulesSkills = restoredViewModel.activeSession.tileListState(for: .harness, kind: .rulesAndSkills).items

        let restoredToggledHook = try #require(restoredHarnessHooks.first(where: { $0.id == hookTileToToggle.id }))
        let restoredToggledMCP = try #require(restoredHarnessMCP.first(where: { $0.id == mcpTileToToggle.id }))
        let restoredToggledSkill = try #require(restoredHarnessRulesSkills.first(where: { $0.id == skillTileToToggle.id }))

        #expect(restoredToggledHook.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(restoredToggledMCP.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(restoredToggledSkill.topAccessory == .icon(systemName: AppSymbols.plus))
    }

    @Test("Formats column count suffix and maps tile statuses to the shared log icons")
    func countSuffixAndStatusStyle() {
        #expect(InfoTileSyntaxTokens.formatCountSuffix(3) == "(3)")
        #expect(InfoTileSyntaxTokens.formatCountSuffix(-1) == "(0)")
        #expect(InfoTileStatus.warning.systemImage == AppSymbols.logWarning)
        #expect(InfoTileStatus.error.systemImage == AppSymbols.logError)
    }

    @Test("InfoTileEntity state copies preserve kind, tags and badge while updating pin and activity")
    func entityCopiesPreserveIdentity() {
        let tile = InfoTileEntity(
            id: "tile",
            codeBadge: "A",
            kind: .hook,
            title: "Title",
            tags: [InfoTileTagItem(category: .scripts, label: "Scripts", count: 2)]
        )

        let pinned = tile.withPinMode(.configurable(isPinned: true))
        #expect(pinned.pinMode == .configurable(isPinned: true))
        #expect(pinned.kind == .hook)
        #expect(pinned.codeBadge == "[A]")
        #expect(pinned.tags == tile.tags)

        let active = tile.withActivity(isActive: true)
        #expect(active.isActive == true)
        #expect(active.topAccessory == .activityRing(activeCount: nil, isSpinning: true))

        let statusTile = InfoTileEntity(id: "status", title: "Status", topAccessory: .status(.error), tags: [])
        #expect(statusTile.withActivity(isActive: true).topAccessory == .status(.error))
    }

    @Test("topMinHeight is derived from tile tokens and fits exactly the configured number of tiles")
    func topMinHeightFitsConfiguredTiles() {
        let workspace = ThemeDimensions.standard.workspace
        let tile = ThemeDimensions.standard.tile
        let count = CGFloat(workspace.topVisibleTileCount)

        let header = workspace.topColumnHeaderTopPadding
            + workspace.topColumnHeaderContentHeight
            + workspace.topColumnHeaderBottomPadding
        let list = count * tile.tileHeight
            + (count - 1) * tile.listSpacing
            + 2 * tile.listVerticalInset

        #expect(workspace.topVisibleTileCount == 3)
        #expect(workspace.topMinHeight == header + list + workspace.topColumnContentBottomPadding)
    }

    @Test("Verifies InfoTileListState pin zones, locked [MA] protection, activity promotion, and drag-and-drop freeze")
    func infoTileListStatePinZonesActivityAndDragFreeze() {
        let viewModel = WorkspaceViewModel(availableAgents: AgentActorTag.sampleMultiAgentSquad)
        var state = viewModel.agentTileListState

        // 1. [MA] (.pinnedLocked) нельзя открепить и нельзя перетащить
        state.togglePin(for: "MA")
        #expect(state.item(for: "MA")?.pinMode == .pinnedLocked)
        #expect(state.beginDrag(id: "MA") == false)

        // 2. Закрепляем [SA-3] булавкой -> он поднимается сразу под [MA], выше незакреплённого активного [SA-1]
        state.togglePin(for: "SA-3")
        #expect(state.item(for: "SA-3")?.pinMode == .configurable(isPinned: true))
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-1", "SA-2"])

        // 3. Когда незакреплённый [SA-2] становится активным вне перетаскивания, он всплывает наверх незакреплённой зоны (после [MA] и закреплённого [SA-3])
        state.setActivity(for: "SA-2", isActive: true)
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-2", "SA-1"])

        // 4. Во время Drag-and-Drop фоновое событие активности НЕ должно менять порядок списка под курсором
        state.setActivity(for: "SA-1", isActive: false)
        #expect(state.beginDrag(id: "SA-2") == true)
        #expect(state.isDragging == true)

        state.setActivity(for: "SA-1", isActive: true)
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-2", "SA-1"])

        // 5. Незакреплённую плитку нельзя поставить выше закреплённых: целевой индекс зажимается границей своей зоны (индекс 2) -> порядок не меняется
        #expect(state.moveDraggedItem(to: "MA") == false)
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-2", "SA-1"])

        // 6. Внутри своей зоны незакреплённая плитка двигается свободно
        #expect(state.moveDraggedItem(to: "SA-1") == true)
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-1", "SA-2"])
        state.endDrag()
        #expect(state.isDragging == false)

        // 7. Закреплённую плитку нельзя утащить в зону незакреплённых
        #expect(state.beginDrag(id: "SA-3") == true)
        #expect(state.moveDraggedItem(to: "SA-2") == false)
        #expect(state.items.map(\.id) == ["MA", "SA-3", "SA-1", "SA-2"])
        state.endDrag()
    }

    @Test("Preserves unsent PromptComposer draft and AgentOutput messages independently for each agent")
    func perAgentPromptDraftAndOutputPreservation() {
        let viewModel = WorkspaceViewModel(availableAgents: AgentActorTag.sampleMultiAgentSquad)

        // 1. В сессии [MA] вводим черновик и отправляем одно сообщение, затем вводим новый неотправленный черновик
        viewModel.activePromptComposerViewModel.promptText = "Initial MA command"
        viewModel.activePromptComposerViewModel.submitPrompt()
        #expect(viewModel.activePromptComposerViewModel.promptText.isEmpty)
        #expect(viewModel.activeOutputViewModel.messages.count == 1)
        #expect(viewModel.activeOutputViewModel.messages.first?.text == "Initial MA command")

        viewModel.activePromptComposerViewModel.promptText = "Unsent draft for MA"

        // 2. Переключаемся на [SA-1]: его история пуста, а поле ввода промпта чистое
        viewModel.selectAgent(.subAgent(index: 1))
        #expect(viewModel.activeOutputViewModel.messages.isEmpty)
        #expect(viewModel.activePromptComposerViewModel.promptText.isEmpty)

        // Вводим черновик для [SA-1], не отправляя его
        viewModel.activePromptComposerViewModel.promptText = "Work in progress for SA-1"

        // 3. Возвращаемся на [MA]: и отправленное сообщение, и неотправленный черновик «Unsent draft for MA» полностью сохранены
        viewModel.selectAgent(.mainAgent)
        #expect(viewModel.activeOutputViewModel.messages.count == 1)
        #expect(viewModel.activeOutputViewModel.messages.first?.text == "Initial MA command")
        #expect(viewModel.activePromptComposerViewModel.promptText == "Unsent draft for MA")

        // 4. Возвращаемся на [SA-1]: его черновик «Work in progress for SA-1» также сохранён
        viewModel.selectAgent(.subAgent(index: 1))
        #expect(viewModel.activeOutputViewModel.messages.isEmpty)
        #expect(viewModel.activePromptComposerViewModel.promptText == "Work in progress for SA-1")
    }

    @Test("Supports any column count variable value in 0...5 range and clamps out-of-range values")
    func columnCountVariablesSupportZeroToFiveAndClamp() {
        let viewModel = WorkspaceViewModel(
            pipelineColumnCount: 5,
            harnessColumnCount: 0,
            contextColumnCount: 4
        )

        #expect(viewModel.pipelineColumnCount == 5)
        #expect(viewModel.harnessColumnCount == 0)
        #expect(viewModel.contextColumnCount == 4)
        #expect(viewModel.columnCount(for: .pipeline) == 5)
        #expect(viewModel.columnCount(for: .harness) == 0)
        #expect(viewModel.columnCount(for: .context) == 4)
        #expect(viewModel.columns(for: .pipeline).count == 5)
        #expect(viewModel.columns(for: .pipeline).map(\.kind) == [.hooks, .mcp, .models, nil, nil])
        #expect(viewModel.columns(for: .harness).isEmpty)

        viewModel.pipelineColumnCount = 2
        #expect(viewModel.columnCount(for: .pipeline) == 2)
        #expect(viewModel.columns(for: .pipeline).map(\.kind) == [.hooks, .mcp])

        viewModel.harnessColumnCount = -3
        #expect(viewModel.harnessColumnCount == 0)

        viewModel.contextColumnCount = 99
        #expect(viewModel.contextColumnCount == 5)
    }

    @Test("Computes 250pt Agents left panel width and remaining right content width in top area")
    func topAreaHorizontalSplitWidths() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        let wideAvailableWidth: CGFloat = 750
        let wideSplit = viewModel.topAreaWidths(
            forAvailableWidth: wideAvailableWidth,
            dimensions: dimensions
        )
        #expect(wideSplit.agentsWidth == 250)
        #expect(wideSplit.contentWidth == 500)

        let narrowAvailableWidth: CGFloat = 150
        let narrowSplit = viewModel.topAreaWidths(
            forAvailableWidth: narrowAvailableWidth,
            dimensions: dimensions
        )
        #expect(narrowSplit.agentsWidth == 150)
        #expect(narrowSplit.contentWidth == 0)
    }

    @Test("Computes 70% / 30% horizontal split on wide widths and enforces 200pt minimum auxiliary width on narrow widths")
    func columnWidthProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При широком окне (totalWidth = 1024, usableWidth = 1000): 70% = 700pt, 30% = 300pt
        let wideTotalWidth: CGFloat = 1000 + dimensions.workspace.columnSpacing
        let wideWidths = viewModel.columnWidths(forTotalWidth: wideTotalWidth, dimensions: dimensions)
        #expect(wideWidths.workspaceWidth == 700)
        #expect(wideWidths.auxiliaryWidth == 300)

        // При узком окне (usableWidth = 500 -> 30% = 150pt < 200pt): колонка Inspector удерживает minWidth = 200pt, воркспейс = 300pt
        let narrowTotalWidth: CGFloat = 500 + dimensions.workspace.columnSpacing
        let narrowWidths = viewModel.columnWidths(forTotalWidth: narrowTotalWidth, dimensions: dimensions)
        #expect(narrowWidths.auxiliaryWidth == dimensions.inspector.columnMinWidth)
        #expect(narrowWidths.workspaceWidth == 300)
    }

    @Test("Top area snugly fits exactly three tiles (topMinHeight) and bottom takes the rest with a 300pt minimum")
    func sectionHeightProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При высокой колонке (usableHeight = 1000): верх впритык под 3 плитки, низ = остаток
        let tallAvailableHeight: CGFloat = 1000 + dimensions.common.dividerThickness
        let tallHeights = viewModel.sectionHeights(forAvailableHeight: tallAvailableHeight, dimensions: dimensions)
        #expect(tallHeights.topHeight == dimensions.workspace.topMinHeight)
        #expect(tallHeights.bottomHeight == 1000 - dimensions.workspace.topMinHeight)

        // При средней высоте (usableHeight = 600): верх = topMinHeight, низ = остаток
        let mediumAvailableHeight: CGFloat = 600 + dimensions.common.dividerThickness
        let mediumHeights = viewModel.sectionHeights(forAvailableHeight: mediumAvailableHeight, dimensions: dimensions)
        #expect(mediumHeights.topHeight == dimensions.workspace.topMinHeight)
        #expect(mediumHeights.bottomHeight == 600 - dimensions.workspace.topMinHeight)

        // При минимальной высоте (usableHeight = 450 < topMinHeight + 300): верх = topMinHeight, низ = 300pt
        let compactAvailableHeight: CGFloat = 450 + dimensions.common.dividerThickness
        let compactHeights = viewModel.sectionHeights(forAvailableHeight: compactAvailableHeight, dimensions: dimensions)
        #expect(compactHeights.topHeight == dimensions.workspace.topMinHeight)
        #expect(compactHeights.bottomHeight == 300)
    }

    @Test("AC-2 & AC-3: Resolves checkout selector badge title, symbol, isolation state, and callbacks across Scratch, Git project, and Non-Git folder modes")
    func checkoutAuthorityBadgeAndIsolationCallbacks() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        languageManager.currentLanguage = .english
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = WorkspaceViewModel()
        var selectedIsolationModes: [WorkspaceIsolationMode] = []
        var promotedProjects: [ProjectResourceConfig] = []

        viewModel.onSelectIsolationMode = { mode in
            selectedIsolationModes.append(mode)
        }
        viewModel.onPromoteActiveScratchToProject = { project in
            promotedProjects.append(project)
        }

        // 1. Scratch-режим (и стартовое состояние nil): бейдж "Scratch", иконка AppSymbols.scratchSandbox и промоушен в проект
        #expect(viewModel.checkoutBadgeTitle == AppStrings.workspaceCheckoutScratchBadge)
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.scratchSandbox)
        #expect(!viewModel.isIsolatedWorktreeActive)

        let scratchSessionID = UUID()
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchSessionID,
            mode: .scratch(sessionID: scratchSessionID),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleScratchRootPath, isDirectory: true)
        )
        let sampleProject = ProjectResourceConfig(
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitProjectPath, isDirectory: true)
        )
        viewModel.applyCheckoutAuthority(scratchAuthority, projects: [sampleProject])
        #expect(viewModel.activeWorkspaceAuthority == scratchAuthority)
        #expect(viewModel.availableProjects.count == Self.singleProjectCount)
        #expect(viewModel.checkoutBadgeTitle == AppStrings.workspaceCheckoutScratchBadge)
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.scratchSandbox)
        #expect(!viewModel.isIsolatedWorktreeActive)

        viewModel.isCheckoutPopoverPresented = true
        viewModel.promoteActiveScratch(to: sampleProject)
        #expect(!viewModel.isCheckoutPopoverPresented)
        #expect(promotedProjects == [sampleProject])

        // 2. Режим Git-репозитория: "main" vs "worktree · main" и AppSymbols.gitBranch vs AppSymbols.worktreeSplit
        let gitSessionID = UUID()
        let gitDirectAuthority = WorkspaceAuthority(
            sessionID: gitSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitProjectPath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleGitProjectPath,
                baseBranchName: SandboxTokens.gitFallbackDefaultBranchName,
                isGitRepository: true,
                isolationMode: .directCheckout
            )
        )
        viewModel.applyCheckoutAuthority(gitDirectAuthority, projects: [sampleProject])
        #expect(!viewModel.isIsolatedWorktreeActive)
        #expect(viewModel.checkoutBadgeTitle == SandboxTokens.gitFallbackDefaultBranchName)
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.gitBranch)

        viewModel.isCheckoutPopoverPresented = true
        viewModel.selectIsolationMode(.isolatedSnapshot)
        #expect(!viewModel.isCheckoutPopoverPresented)
        #expect(selectedIsolationModes == [.isolatedSnapshot])

        let gitIsolatedAuthority = WorkspaceAuthority(
            sessionID: gitSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitWorktreePath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleGitProjectPath,
                baseBranchName: SandboxTokens.gitFallbackDefaultBranchName,
                isGitRepository: true,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: Self.sampleGitWorktreePath
            )
        )
        viewModel.applyCheckoutAuthority(gitIsolatedAuthority, projects: [sampleProject])
        #expect(viewModel.isIsolatedWorktreeActive)
        #expect(
            viewModel.checkoutBadgeTitle
                == "\(AppStrings.workspaceCheckoutWorktreeBadgePrefix)\(SandboxTokens.gitFallbackDefaultBranchName)"
        )
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.worktreeSplit)

        // 3. Режим обычной папки проекта без Git: "folderName" vs "worktree · folderName" и AppSymbols.folder vs AppSymbols.worktreeSplit
        let nonGitSessionID = UUID()
        let nonGitDirectAuthority = WorkspaceAuthority(
            sessionID: nonGitSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleNonGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleNonGitProjectPath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleNonGitProjectPath,
                baseBranchName: nil,
                isGitRepository: false,
                isolationMode: .directCheckout
            )
        )
        viewModel.applyCheckoutAuthority(nonGitDirectAuthority)
        #expect(!viewModel.isIsolatedWorktreeActive)
        #expect(viewModel.checkoutBadgeTitle == Self.sampleNonGitFolderName)
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.folder)

        let nonGitIsolatedAuthority = WorkspaceAuthority(
            sessionID: nonGitSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleNonGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitWorktreePath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleNonGitProjectPath,
                baseBranchName: nil,
                isGitRepository: false,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: Self.sampleGitWorktreePath
            )
        )
        viewModel.applyCheckoutAuthority(nonGitIsolatedAuthority)
        #expect(viewModel.isIsolatedWorktreeActive)
        #expect(
            viewModel.checkoutBadgeTitle
                == "\(AppStrings.workspaceCheckoutWorktreeBadgePrefix)\(Self.sampleNonGitFolderName)"
        )
        #expect(viewModel.checkoutBadgeSystemImage == AppSymbols.worktreeSplit)
    }

    @Test("Verifies integrated terminal mode switching, focus transfer, directory synchronization, and session cleanup (AC-2, AC-4, AC-5, AC-7)")
    func integratedTerminalModeSwitchingFocusAndSessionLifecycle() {
        let initialActivityCount = 0
        let firstActivityCount = 1
        let secondActivityCount = 2
        let firstSubAgentIndex = 1

        let terminalPool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let viewModel = WorkspaceViewModel(
            availableAgents: AgentActorTag.sampleMultiAgentSquad,
            terminalSessionPool: terminalPool
        )

        // 1. Дефолтный режим ввода: .prompt, доступны [.prompt, .terminal] (AC-2)
        #expect(viewModel.selectedBottomInputMode == .prompt)
        #expect(viewModel.availableBottomInputModes == [.prompt, .terminal])

        var terminalActivityCount = initialActivityCount
        viewModel.onTerminalActivityDidOccur = {
            terminalActivityCount += firstActivityCount
        }

        // 2. Переключение selectBottomInputMode(.terminal): активирует .terminal, ставит activeTerminalController.isFocused == true,
        // снимает фокус с activePromptComposerViewModel (AC-2)
        viewModel.activePromptComposerViewModel.focus()
        #expect(viewModel.activePromptComposerViewModel.isFocused)

        // Снятие фокуса с нижнего слота до создания терминала не инициализирует сессию терминала лениво
        viewModel.unfocusBottomInput()
        #expect(!viewModel.activePromptComposerViewModel.isFocused)
        #expect(terminalPool.activeSessionIDs.isEmpty)

        viewModel.activePromptComposerViewModel.focus()
        viewModel.selectBottomInputMode(.terminal)
        #expect(viewModel.selectedBottomInputMode == .terminal)
        #expect(viewModel.activeTerminalController.isFocused)
        #expect(!viewModel.activePromptComposerViewModel.isFocused)

        // Повторный вызов того же режима — idempotent no-op
        viewModel.selectBottomInputMode(.terminal)
        #expect(viewModel.selectedBottomInputMode == .terminal)
        #expect(terminalActivityCount == initialActivityCount)

        // 3. Обратное переключение selectBottomInputMode(.prompt): возвращает .prompt, ставит activeTerminalController.isFocused == false,
        // возвращает фокус activePromptComposerViewModel и вызывает onTerminalActivityDidOccur (AC-7)
        viewModel.selectBottomInputMode(.prompt)
        #expect(viewModel.selectedBottomInputMode == .prompt)
        #expect(!viewModel.activeTerminalController.isFocused)
        #expect(viewModel.activePromptComposerViewModel.isFocused)
        #expect(terminalActivityCount == firstActivityCount)

        // 4. Циклическое переключение toggleBottomInputMode() (⌘J): .prompt -> .terminal -> .prompt
        viewModel.toggleBottomInputMode()
        #expect(viewModel.selectedBottomInputMode == .terminal)
        #expect(viewModel.activeTerminalController.isFocused)

        viewModel.toggleBottomInputMode()
        #expect(viewModel.selectedBottomInputMode == .prompt)
        #expect(!viewModel.activeTerminalController.isFocused)
        #expect(terminalActivityCount == secondActivityCount)

        // 5. Общий экземпляр activeTerminalController для [MA] и [SA-1..3] внутри одного чата (authority.sessionID)
        let chatSessionID = UUID()
        let initialAuthority = WorkspaceAuthority(
            sessionID: chatSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitProjectPath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleGitProjectPath,
                baseBranchName: SandboxTokens.gitFallbackDefaultBranchName,
                isGitRepository: true,
                isolationMode: .directCheckout
            )
        )
        viewModel.applyCheckoutAuthority(initialAuthority)

        let terminalControllerForMainAgent = viewModel.activeTerminalController
        #expect(terminalControllerForMainAgent.sessionID == chatSessionID)
        #expect(terminalControllerForMainAgent.rootDirectoryPath == Self.sampleGitProjectPath)

        // Переключаем агента на [SA-1]
        viewModel.selectAgent(.subAgent(index: firstSubAgentIndex))
        let terminalControllerForSubAgent1 = viewModel.activeTerminalController
        #expect(terminalControllerForSubAgent1 === terminalControllerForMainAgent)
        #expect(terminalControllerForSubAgent1.sessionID == chatSessionID)

        // 6. Смена rootDirectoryPath при вызове applyCheckoutAuthority (переход в Worktree, AC-4)
        let worktreeAuthority = WorkspaceAuthority(
            sessionID: chatSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitWorktreePath, isDirectory: true),
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: Self.sampleGitProjectPath,
                baseBranchName: SandboxTokens.gitFallbackDefaultBranchName,
                isGitRepository: true,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: Self.sampleGitWorktreePath
            )
        )
        viewModel.applyCheckoutAuthority(worktreeAuthority)
        #expect(viewModel.activeTerminalController.rootDirectoryPath == Self.sampleGitWorktreePath)

        // 7. Очистка сессии терминала через removeTerminalSession(for: sessionID) (AC-5)
        #expect(viewModel.terminalSessionPool.existingController(for: chatSessionID) != nil)
        viewModel.removeTerminalSession(for: chatSessionID)
        #expect(viewModel.terminalSessionPool.existingController(for: chatSessionID) == nil)
    }

    @Test("AC-8: Dynamically rotates spinning activity ring across [THK], [DEC], and [EXC] model tiles during streaming and resets on completion")
    func dynamicModelTileSpinnerRotationDuringStreaming() {
        let viewModel = WorkspaceViewModel(availableAgents: [.mainAgent])
        guard let session = viewModel.session(for: .mainAgent) else {
            Issue.record("Failed to find session for main agent")
            return
        }

        let thkID = AgentModelModuleKind.thinking.tileID(for: .mainAgent)
        let decID = AgentModelModuleKind.decision.tileID(for: .mainAgent)
        let excID = AgentModelModuleKind.execution.tileID(for: .mainAgent)

        let initialModels = session.tileListState(for: .pipeline, kind: .models)
        #expect(initialModels.items.count == 3)
        #expect(initialModels.items.allSatisfy { !$0.isActive })

        // 1. Стриминг в модуле [THK]: только [THK] активен и вращает activityRing
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: true, activeModule: .thinking)
        let thkStreamingModels = session.tileListState(for: .pipeline, kind: .models)

        let thk1 = thkStreamingModels.items.first(where: { $0.id == thkID })
        let dec1 = thkStreamingModels.items.first(where: { $0.id == decID })
        let exc1 = thkStreamingModels.items.first(where: { $0.id == excID })

        #expect(thk1?.isActive == true)
        #expect(thk1?.topAccessory == .activityRing(activeCount: nil, isSpinning: true))
        #expect(dec1?.isActive == false)
        #expect(dec1?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(exc1?.isActive == false)
        #expect(exc1?.topAccessory == .icon(systemName: AppSymbols.plus))

        // 2. Стриминг переходит в модуль [DEC]: спиннер перемещается на [DEC], а [THK] и [EXC] сбрасываются
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: true, activeModule: .decision)
        let decStreamingModels = session.tileListState(for: .pipeline, kind: .models)

        let thk2 = decStreamingModels.items.first(where: { $0.id == thkID })
        let dec2 = decStreamingModels.items.first(where: { $0.id == decID })
        let exc2 = decStreamingModels.items.first(where: { $0.id == excID })

        #expect(thk2?.isActive == false)
        #expect(thk2?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(dec2?.isActive == true)
        #expect(dec2?.topAccessory == .activityRing(activeCount: nil, isSpinning: true))
        #expect(exc2?.isActive == false)
        #expect(exc2?.topAccessory == .icon(systemName: AppSymbols.plus))

        // 3. Стриминг переходит в модуль [EXC]: спиннер перемещается на [EXC], а [THK] и [DEC] сбрасываются
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: true, activeModule: .execution)
        let excStreamingModels = session.tileListState(for: .pipeline, kind: .models)

        let thk3 = excStreamingModels.items.first(where: { $0.id == thkID })
        let dec3 = excStreamingModels.items.first(where: { $0.id == decID })
        let exc3 = excStreamingModels.items.first(where: { $0.id == excID })

        #expect(thk3?.isActive == false)
        #expect(thk3?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(dec3?.isActive == false)
        #expect(dec3?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(exc3?.isActive == true)
        #expect(exc3?.topAccessory == .activityRing(activeCount: nil, isSpinning: true))

        // 4. Завершение стриминга (isStreaming == false): все 3 плитки сбрасывают спиннер
        viewModel.applyStreamingState(for: .mainAgent, isStreaming: false)
        let finishedModels = session.tileListState(for: .pipeline, kind: .models)

        let thk4 = finishedModels.items.first(where: { $0.id == thkID })
        let dec4 = finishedModels.items.first(where: { $0.id == decID })
        let exc4 = finishedModels.items.first(where: { $0.id == excID })

        #expect(thk4?.isActive == false)
        #expect(thk4?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(dec4?.isActive == false)
        #expect(dec4?.topAccessory == .icon(systemName: AppSymbols.plus))
        #expect(exc4?.isActive == false)
        #expect(exc4?.topAccessory == .icon(systemName: AppSymbols.plus))
    }

    @Test("AC-13: Controls Workspace Trust banner visibility, Stay Restricted session dismissal, and Trust Workspace approval callback")
    func workspaceTrustBannerVisibilityDismissalAndApproval() {
        let viewModel = WorkspaceViewModel()
        var recordedTrustDecisions: [Bool] = []
        viewModel.onSetActiveWorkspaceTrust = { isTrusted in
            recordedTrustDecisions.append(isTrusted)
        }

        // 1. Стартовое состояние без authority и Scratch-сессия никогда не показывают баннер доверия
        #expect(!viewModel.shouldShowWorkspaceTrustBanner)

        let scratchSessionID = UUID()
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchSessionID,
            mode: .scratch(sessionID: scratchSessionID),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleScratchRootPath, isDirectory: true),
            isWorkspaceTrusted: false
        )
        viewModel.applyCheckoutAuthority(scratchAuthority)
        #expect(viewModel.activeWorkspaceAuthority?.isWorkspaceTrusted == true)
        #expect(!viewModel.shouldShowWorkspaceTrustBanner)

        // 2. Недоверенная проектная сессия показывает баннер; Stay Restricted скрывает баннер только для текущей сессии
        let firstProjectSessionID = UUID()
        let untrustedProjectAuthority = WorkspaceAuthority(
            sessionID: firstProjectSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitProjectPath, isDirectory: true),
            isWorkspaceTrusted: false
        )
        viewModel.applyCheckoutAuthority(untrustedProjectAuthority)
        #expect(viewModel.shouldShowWorkspaceTrustBanner)

        viewModel.stayRestrictedInActiveWorkspace()
        #expect(!viewModel.shouldShowWorkspaceTrustBanner)
        #expect(viewModel.activeWorkspaceAuthority?.isWorkspaceTrusted == false)
        #expect(recordedTrustDecisions.isEmpty)

        // 3. Другая сессия в недоверенном проекте снова показывает баннер, а Trust Workspace выдаёт доверие и вызывает колбэк
        let secondProjectSessionID = UUID()
        let secondUntrustedAuthority = WorkspaceAuthority(
            sessionID: secondProjectSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleGitProjectPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleGitProjectPath, isDirectory: true),
            isWorkspaceTrusted: false
        )
        viewModel.applyCheckoutAuthority(secondUntrustedAuthority)
        #expect(viewModel.shouldShowWorkspaceTrustBanner)

        viewModel.trustActiveWorkspace()
        #expect(!viewModel.shouldShowWorkspaceTrustBanner)
        #expect(viewModel.activeWorkspaceAuthority?.isWorkspaceTrusted == true)
        #expect(recordedTrustDecisions == [true])
    }
}

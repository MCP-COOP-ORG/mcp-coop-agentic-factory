//
//  WorkspaceViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace/ViewModels
//  Модульные тесты WorkspaceViewModel: заголовок Workspace/Agents, переключатель вкладок (Pipeline / Harness / Context), сплит 70%/30%, 30%/70%, 250pt Agents, переменные колонок (0...5: Pipeline=3, Harness=3, Context=1), бейдж на разделителе и граф сессий агентов с сохранением черновика промпта и истории
//

import CoreGraphics
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceViewModel Tests", .serialized)
@MainActor
struct WorkspaceViewModelTests {

    @Test("Returns persistent localized Workspace and Agents titles across English and Russian locales")
    func persistentWorkspaceAndAgentsTitles() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = WorkspaceViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.title == "Workspace")
        #expect(viewModel.agentsHeaderTitle == "Agents")

        languageManager.currentLanguage = .russian
        #expect(viewModel.title == "Рабочая область")
        #expect(viewModel.agentsHeaderTitle == "Агенты")
    }

    @Test("Initializes with Pipeline, Harness, Context tabs, icons, column count variables (3, 3, 1), and defaults to Pipeline")
    func defaultTabsAndInitialSelection() {
        let viewModel = WorkspaceViewModel()

        #expect(viewModel.availableTabs == [.pipeline, .harness, .context])
        #expect(viewModel.selectedTab == .pipeline)
        #expect(WorkspaceTopTab.pipeline.title == "Pipeline")
        #expect(WorkspaceTopTab.harness.title == "Harness")
        #expect(WorkspaceTopTab.context.title == "Context")
        #expect(WorkspaceTopTab.pipeline.systemImage == AppSymbols.tabPipeline)
        #expect(WorkspaceTopTab.harness.systemImage == AppSymbols.tabHarness)
        #expect(WorkspaceTopTab.context.systemImage == AppSymbols.tabContext)
        #expect(WorkspaceTopTab.pipeline.accessibilityID == AppAccessibilityIDs.workspaceTabPipeline)
        #expect(WorkspaceTopTab.harness.accessibilityID == AppAccessibilityIDs.workspaceTabHarness)
        #expect(WorkspaceTopTab.context.accessibilityID == AppAccessibilityIDs.workspaceTabContext)

        // Переменные количества колонок по умолчанию: pipelineColumnCount = 3, harnessColumnCount = 3, contextColumnCount = 1
        #expect(viewModel.pipelineColumnCount == 3)
        #expect(viewModel.harnessColumnCount == 3)
        #expect(viewModel.contextColumnCount == 1)
        #expect(viewModel.activeTopColumnCount == 3)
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

        // Переключение на .harness (3 колонки) и .context (1 колонка) обновляет состояние и вызывает колбэк
        viewModel.selectTab(.harness)
        #expect(viewModel.selectedTab == .harness)
        #expect(viewModel.activeTopColumnCount == 3)
        #expect(callbackHistory == [.harness])

        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .context)
        #expect(viewModel.activeTopColumnCount == 1)
        #expect(callbackHistory == [.harness, .context])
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

    @Test("Remembers last selected tab per agent in memory while defaulting all agents to Pipeline on launch")
    func perAgentTabMemoryAndDividerBadge() {
        var selectedAgentHistory: [AgentActorTag] = []
        let viewModel = WorkspaceViewModel(
            onAgentSelected: { agent in
                selectedAgentHistory.append(agent)
            }
        )

        // На старте активен [MA], у всех агентов открыта первая вкладка .pipeline
        #expect(viewModel.availableAgents == [.mainAgent, .subAgent(index: 1), .subAgent(index: 2)])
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

        // Переключаемся на [SA-2]: у него по-прежнему открыт дефолтный .pipeline
        viewModel.selectAgent(.subAgent(index: 2))
        #expect(viewModel.activeAgentBadge == "[SA-2]")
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

    @Test("Preserves unsent PromptComposer draft and AgentOutput messages independently for each agent")
    func perAgentPromptDraftAndOutputPreservation() {
        let viewModel = WorkspaceViewModel()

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

        viewModel.pipelineColumnCount = 2
        #expect(viewModel.columnCount(for: .pipeline) == 2)

        viewModel.harnessColumnCount = -3
        #expect(viewModel.harnessColumnCount == 0)

        viewModel.contextColumnCount = 99
        #expect(viewModel.contextColumnCount == 5)
    }

    @Test("Computes 250pt Agents left panel width and remaining right content width in top area")
    func topAreaHorizontalSplitWidths() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        let wideAvailableWidth: CGFloat = 750 + dimensions.dividerThickness
        let wideSplit = viewModel.topAreaWidths(
            forAvailableWidth: wideAvailableWidth,
            dimensions: dimensions
        )
        #expect(wideSplit.agentsWidth == 250)
        #expect(wideSplit.contentWidth == 500)

        let narrowAvailableWidth: CGFloat = 150 + dimensions.dividerThickness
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
        let wideTotalWidth: CGFloat = 1000 + dimensions.workspaceColumnSpacing
        let wideWidths = viewModel.columnWidths(forTotalWidth: wideTotalWidth, dimensions: dimensions)
        #expect(wideWidths.workspaceWidth == 700)
        #expect(wideWidths.auxiliaryWidth == 300)

        // При узком окне (usableWidth = 500 -> 30% = 150pt < 200pt): колонка Inspector удерживает minWidth = 200pt, воркспейс = 300pt
        let narrowTotalWidth: CGFloat = 500 + dimensions.workspaceColumnSpacing
        let narrowWidths = viewModel.columnWidths(forTotalWidth: narrowTotalWidth, dimensions: dimensions)
        #expect(narrowWidths.auxiliaryWidth == dimensions.inspectorColumnMinWidth)
        #expect(narrowWidths.workspaceWidth == 300)
    }

    @Test("Computes 30% / 70% vertical split inside Workspace and enforces 220pt top / 300pt bottom minimum heights")
    func sectionHeightProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При высокой колонке (usableHeight = 1000): верх 30% = 300pt, низ 70% = 700pt
        let tallAvailableHeight: CGFloat = 1000 + dimensions.dividerThickness
        let tallHeights = viewModel.sectionHeights(forAvailableHeight: tallAvailableHeight, dimensions: dimensions)
        #expect(tallHeights.topHeight == 300)
        #expect(tallHeights.bottomHeight == 700)

        // При средней высоте (usableHeight = 600 -> 30% = 180pt < 220pt): верх удерживает minHeight = 220pt, низ = 380pt
        let mediumAvailableHeight: CGFloat = 600 + dimensions.dividerThickness
        let mediumHeights = viewModel.sectionHeights(forAvailableHeight: mediumAvailableHeight, dimensions: dimensions)
        #expect(mediumHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(mediumHeights.bottomHeight == 380)

        // При минимальной высоте (usableHeight = 450 < 220 + 300): верх = 220pt, низ = 300pt
        let compactAvailableHeight: CGFloat = 450 + dimensions.dividerThickness
        let compactHeights = viewModel.sectionHeights(forAvailableHeight: compactAvailableHeight, dimensions: dimensions)
        #expect(compactHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(compactHeights.bottomHeight == 300)
    }
}

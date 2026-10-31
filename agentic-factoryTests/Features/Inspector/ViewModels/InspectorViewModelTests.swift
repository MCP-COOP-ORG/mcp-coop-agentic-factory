//
//  InspectorViewModelTests.swift
//  agentic-factoryTests
//  Features/Inspector/ViewModels
//  Модульные тесты панели инспектора и капсульной сортировки вкладок (Logs / Changes / Artifacts)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("InspectorViewModel Tests", .serialized)
@MainActor
struct InspectorViewModelTests {

    @Test("Defaults to Logs tab with all 3 localized tabs and SF Symbols")
    func defaultTabsAndInitialSelection() {
        let viewModel = InspectorViewModel()

        #expect(viewModel.availableTabs == [.logs, .changes, .artifacts])
        #expect(viewModel.selectedTab == .logs)
        #expect(InspectorTab.logs.systemImage == AppSymbols.tabLogs)
        #expect(InspectorTab.changes.systemImage == AppSymbols.tabChanges)
        #expect(InspectorTab.artifacts.systemImage == AppSymbols.tabArtifacts)
    }

    @Test("Resolves localized tab titles for English and Russian")
    func localizedTabTitles() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        let viewModel = InspectorViewModel()

        shared.currentLanguage = .english
        #expect(viewModel.title == "Logs")
        viewModel.selectTab(.changes)
        #expect(viewModel.title == "Changes")
        viewModel.selectTab(.artifacts)
        #expect(viewModel.title == "Artifacts")

        shared.currentLanguage = .russian
        viewModel.selectTab(.logs)
        #expect(viewModel.title == "Логи")
        viewModel.selectTab(.changes)
        #expect(viewModel.title == "Изменения")
        viewModel.selectTab(.artifacts)
        #expect(viewModel.title == "Артефакты")
    }

    @Test("Each Inspector tab starts on Reset (All) as the first option and exposes domain sort criteria")
    func initialSortStateAndFirstResetInvariant() {
        let viewModel = InspectorViewModel()

        // Logs: 1 Reset + 4 AgentLogLevel = 5 опций
        #expect(viewModel.logsViewModel.options.count == 5)
        #expect(viewModel.logsViewModel.isResetSelected)
        #expect(viewModel.logsViewModel.activeCriterion == nil)
        #expect(viewModel.logsViewModel.selectedOption == viewModel.logsViewModel.options.first)
        #expect(viewModel.logsViewModel.selectedOption.systemImage == AppSymbols.sortResetAll)
        #expect(viewModel.logsViewModel.pickerConfig == .sortBarIconOnly)

        // Changes: 1 Reset + 2 WorkspaceChangeKind = 3 опции
        #expect(viewModel.changesViewModel.options.count == 3)
        #expect(viewModel.changesViewModel.isResetSelected)
        #expect(viewModel.changesViewModel.activeCriterion == nil)
        #expect(viewModel.changesViewModel.selectedOption == viewModel.changesViewModel.options.first)

        // Artifacts: 1 Reset + 4 AgentArtifactKind = 5 опций
        #expect(viewModel.artifactsViewModel.options.count == 5)
        #expect(viewModel.artifactsViewModel.isResetSelected)
        #expect(viewModel.artifactsViewModel.activeCriterion == nil)
        #expect(viewModel.artifactsViewModel.selectedOption == viewModel.artifactsViewModel.options.first)
    }

    @Test("Selecting criteria, resetting sort, and preserving sort state across tab switches")
    func sortSelectionResetAndTabPersistence() {
        let viewModel = InspectorViewModel()

        // Выбираем критерии в каждой вкладке
        viewModel.logsViewModel.selectCriterion(.error)
        #expect(viewModel.logsViewModel.activeCriterion == .error)
        #expect(!viewModel.logsViewModel.isResetSelected)

        viewModel.selectTab(.changes)
        viewModel.changesViewModel.selectCriterion(.modified)
        #expect(viewModel.changesViewModel.activeCriterion == .modified)

        viewModel.selectTab(.artifacts)
        viewModel.artifactsViewModel.selectCriterion(.walkthrough)
        #expect(viewModel.artifactsViewModel.activeCriterion == .walkthrough)

        // При возврате на вкладку Logs выбранный фильтр (.error) сохраняется
        viewModel.selectTab(.logs)
        #expect(viewModel.logsViewModel.activeCriterion == .error)

        // Сброс возвращает к первому элементу (.reset / All)
        viewModel.logsViewModel.resetSort()
        #expect(viewModel.logsViewModel.isResetSelected)
        #expect(viewModel.logsViewModel.activeCriterion == nil)
    }

    @Test("Resolves localized sort titles and tooltips for Logs, Changes, and Artifacts in English and Russian")
    func localizedSortCriteriaTitlesAndTooltips() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        let viewModel = InspectorViewModel(sortPickerConfig: .sortBarIconAndTitle)
        #expect(viewModel.logsViewModel.pickerConfig == .sortBarIconAndTitle)

        shared.currentLanguage = .english
        #expect(viewModel.logsViewModel.sortState.resetOption.title == "All")
        #expect(viewModel.logsViewModel.sortState.resetOption.tooltip == "Show All (Reset Sort)")
        #expect(AgentLogLevel.success.title == "Success")
        #expect(AgentLogLevel.info.title == "Info")
        #expect(AgentLogLevel.warning.title == "Warnings")
        #expect(AgentLogLevel.error.title == "Errors")
        #expect(WorkspaceChangeKind.added.title == "New Files")
        #expect(WorkspaceChangeKind.modified.title == "Modified Files")
        #expect(AgentArtifactKind.plan.title == "Plans")
        #expect(AgentArtifactKind.walkthrough.title == "Walkthroughs")
        #expect(AgentArtifactKind.image.title == "Images")
        #expect(AgentArtifactKind.attachment.title == "Attached Files")

        shared.currentLanguage = .russian
        #expect(viewModel.logsViewModel.sortState.resetOption.title == "Все")
        #expect(viewModel.logsViewModel.sortState.resetOption.tooltip == "Показать все (Сбросить сортировку)")
        #expect(AgentLogLevel.success.title == "Успех")
        #expect(AgentLogLevel.info.title == "Инфо")
        #expect(AgentLogLevel.warning.title == "Предупреждения")
        #expect(AgentLogLevel.error.title == "Ошибки")
        #expect(WorkspaceChangeKind.added.title == "Новые файлы")
        #expect(WorkspaceChangeKind.modified.title == "Изменённые файлы")
        #expect(AgentArtifactKind.plan.title == "Планы")
        #expect(AgentArtifactKind.walkthrough.title == "Отчёты проверки")
        #expect(AgentArtifactKind.image.title == "Изображения")
        #expect(AgentArtifactKind.attachment.title == "Прикреплённые файлы")
    }

    @Test("Resolves semantic status colors for AgentLogLevel in WarmGraphiteTheme and LightTheme")
    func logLevelSemanticColorsPerTheme() {
        let darkTheme = WarmGraphiteTheme()
        let lightTheme = LightTheme()
        let viewModel = InspectorViewModel()

        #expect(viewModel.logsViewModel.sortState.resetOption.symbolColor(in: darkTheme) == nil)
        #expect(AgentLogLevel.success.symbolColor(in: darkTheme) == darkTheme.statusSuccess)
        #expect(AgentLogLevel.info.symbolColor(in: darkTheme) == darkTheme.statusInfo)
        #expect(AgentLogLevel.warning.symbolColor(in: darkTheme) == darkTheme.statusWarning)
        #expect(AgentLogLevel.error.symbolColor(in: darkTheme) == darkTheme.statusError)

        #expect(AgentLogLevel.success.symbolColor(in: lightTheme) == lightTheme.statusSuccess)
        #expect(AgentLogLevel.info.symbolColor(in: lightTheme) == lightTheme.statusInfo)
        #expect(AgentLogLevel.warning.symbolColor(in: lightTheme) == lightTheme.statusWarning)
        #expect(AgentLogLevel.error.symbolColor(in: lightTheme) == lightTheme.statusError)

        #expect(WorkspaceChangeKind.added.symbolColor(in: darkTheme) == nil)
        #expect(AgentArtifactKind.plan.symbolColor(in: darkTheme) == nil)
    }
}

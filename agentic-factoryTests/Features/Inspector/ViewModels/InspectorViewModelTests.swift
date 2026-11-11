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
        #expect(viewModel.logsViewModel.selectedOption.systemImage == AppSymbols.tabLogs)
        #expect(viewModel.logsViewModel.pickerConfig == .sortBarIconOnly)

        // Changes: 1 Reset + 3 AgentChangeKind (added, modified, deleted) = 4 опции
        #expect(viewModel.changesViewModel.options.count == 4)
        #expect(viewModel.changesViewModel.isResetSelected)
        #expect(viewModel.changesViewModel.activeCriterion == nil)
        #expect(viewModel.changesViewModel.selectedOption == viewModel.changesViewModel.options.first)
        #expect(viewModel.changesViewModel.selectedOption.systemImage == AppSymbols.tabChanges)

        // Artifacts: 1 Reset + 4 AgentArtifactKind = 5 опций
        #expect(viewModel.artifactsViewModel.options.count == 5)
        #expect(viewModel.artifactsViewModel.isResetSelected)
        #expect(viewModel.artifactsViewModel.activeCriterion == nil)
        #expect(viewModel.artifactsViewModel.selectedOption == viewModel.artifactsViewModel.options.first)
        #expect(viewModel.artifactsViewModel.selectedOption.systemImage == AppSymbols.tabArtifacts)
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
        #expect(AgentChangeKind.added.title == "New Files")
        #expect(AgentChangeKind.modified.title == "Modified Files")
        #expect(AgentChangeKind.deleted.title == "Deleted Files")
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
        #expect(AgentChangeKind.added.title == "Новые файлы")
        #expect(AgentChangeKind.modified.title == "Изменённые файлы")
        #expect(AgentChangeKind.deleted.title == "Удалённые файлы")
        #expect(AgentArtifactKind.plan.title == "Планы")
        #expect(AgentArtifactKind.walkthrough.title == "Отчёты проверки")
        #expect(AgentArtifactKind.image.title == "Изображения")
        #expect(AgentArtifactKind.attachment.title == "Прикреплённые файлы")
    }

    @Test("AC-4: Captures and restores SessionInspectorSnapshot including active tab, sort criteria, and collapsed groups")
    func inspectorSnapshotRoundTripAndReset() {
        let viewModel = InspectorViewModel()
        var emittedSnapshots: [SessionInspectorSnapshot] = []
        viewModel.onInspectorStateDidChange = { snapshot in
            emittedSnapshots.append(snapshot)
        }

        let targetDirectory = AgentChangeSampleCatalog.changesViewsDirectory
        viewModel.selectTab(.changes)
        viewModel.logsViewModel.selectCriterion(.warning)
        viewModel.changesViewModel.selectCriterion(.modified)
        viewModel.changesViewModel.toggleDirectory(targetDirectory)
        viewModel.artifactsViewModel.selectCriterion(.plan)
        viewModel.artifactsViewModel.toggleCategory(.walkthrough)

        #expect(!emittedSnapshots.isEmpty)
        let captured = viewModel.makeInspectorSnapshot()
        #expect(captured.selectedTabRawValue == InspectorTab.changes.rawValue)
        #expect(captured.selectedLogCriterionRawValue == AgentLogLevel.warning.rawValue)
        #expect(captured.selectedChangeCriterionRawValue == AgentChangeKind.modified.rawValue)
        #expect(captured.selectedArtifactCriterionRawValue == AgentArtifactKind.plan.rawValue)
        #expect(captured.collapsedChangeDirectories == [targetDirectory])
        #expect(captured.collapsedArtifactCategories == [AgentArtifactKind.walkthrough.rawValue])

        // Сброс к nil для нового чата возвращает дефолтное состояние без лишних вызовов колбэка
        let countBeforeReset = emittedSnapshots.count
        viewModel.applyInspectorSnapshot(nil)
        #expect(emittedSnapshots.count == countBeforeReset)
        #expect(viewModel.selectedTab == .logs)
        #expect(viewModel.logsViewModel.isResetSelected)
        #expect(viewModel.changesViewModel.isResetSelected)
        #expect(viewModel.changesViewModel.isDirectoryExpanded(targetDirectory))
        #expect(viewModel.artifactsViewModel.isResetSelected)
        #expect(viewModel.artifactsViewModel.isCategoryExpanded(.walkthrough))

        // Применение сохранённого слепка восстанавливает все настройки чата один-в-один
        viewModel.applyInspectorSnapshot(captured)
        #expect(emittedSnapshots.count == countBeforeReset)
        #expect(viewModel.selectedTab == .changes)
        #expect(viewModel.logsViewModel.activeCriterion == .warning)
        #expect(viewModel.changesViewModel.activeCriterion == .modified)
        #expect(!viewModel.changesViewModel.isDirectoryExpanded(targetDirectory))
        #expect(viewModel.artifactsViewModel.activeCriterion == .plan)
        #expect(!viewModel.artifactsViewModel.isCategoryExpanded(.walkthrough))
    }

    @Test("Emits onTabSelected on manual tab switch, ignores duplicate tab selection, and suppresses callback during snapshot restoration")
    func onTabSelectedCallbackAndSnapshotSuppression() {
        let viewModel = InspectorViewModel()
        var selectedTabs: [InspectorTab] = []
        viewModel.onTabSelected = { tab in
            selectedTabs.append(tab)
        }

        // Повторный клик по уже активной вкладке Logs не должен вызывать колбэк
        viewModel.selectTab(.logs)
        #expect(selectedTabs.isEmpty)

        // Переходы Logs -> Changes -> Artifacts -> Changes вызывают колбэк ровно при смене вкладки
        viewModel.selectTab(.changes)
        viewModel.selectTab(.changes)
        viewModel.selectTab(.artifacts)
        viewModel.selectTab(.changes)
        #expect(selectedTabs == [.changes, .artifacts, .changes])

        // Восстановление и сброс слепка сессии не должны повторно триггерить onTabSelected
        let captured = viewModel.makeInspectorSnapshot()
        let countBeforeRestore = selectedTabs.count
        viewModel.applyInspectorSnapshot(nil)
        viewModel.applyInspectorSnapshot(captured)
        #expect(selectedTabs.count == countBeforeRestore)
    }
}

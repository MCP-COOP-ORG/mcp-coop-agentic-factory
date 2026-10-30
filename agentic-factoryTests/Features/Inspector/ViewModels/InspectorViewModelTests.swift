//
//  InspectorViewModelTests.swift
//  agentic-factoryTests
//  Features/Inspector/ViewModels
//  Модульные тесты панели инспектора (Logs / Changes / Artifacts)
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
}

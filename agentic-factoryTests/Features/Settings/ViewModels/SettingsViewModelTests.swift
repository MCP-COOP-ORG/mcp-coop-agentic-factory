//
//  SettingsViewModelTests.swift
//  agentic-factoryTests
//  Features/Settings/ViewModels
//  Модульные тесты стейт-машины модального окна настроек (SettingsViewModel)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SettingsViewModel Tests")
@MainActor
struct SettingsViewModelTests {

    @Test("Defaults to Appearance section and handles section selection")
    func defaultAndSelection() {
        let viewModel = SettingsViewModel()
        #expect(viewModel.selectedSection == .appearance)

        viewModel.selectSection(.appearance)
        #expect(viewModel.selectedSection == .appearance)
    }
}

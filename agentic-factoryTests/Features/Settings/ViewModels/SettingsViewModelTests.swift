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

    @Test("Defaults to General section and switches to Appearance section")
    func defaultAndSelection() {
        let viewModel = SettingsViewModel()
        #expect(viewModel.selectedSection == .general)

        viewModel.selectSection(.appearance)
        #expect(viewModel.selectedSection == .appearance)

        viewModel.selectSection(.general)
        #expect(viewModel.selectedSection == .general)
    }
}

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

    @Test("Builds ordered sidebar groups for Settings, empty Projects, and Not in Project")
    func sidebarGroupsStructure() {
        let viewModel = SettingsViewModel()

        #expect(viewModel.sidebarGroups == [
            SettingsSidebarGroup(kind: .settings, sections: [.general, .appearance]),
            SettingsSidebarGroup(kind: .projects, sections: []),
            SettingsSidebarGroup(kind: .notInProject, sections: [.conversations])
        ])
    }

    @Test("Defaults to General section and switches between General, Appearance, and Conversations")
    func defaultAndSelection() {
        let viewModel = SettingsViewModel()
        #expect(viewModel.selectedSection == .general)

        viewModel.selectSection(.appearance)
        #expect(viewModel.selectedSection == .appearance)

        viewModel.selectSection(.conversations)
        #expect(viewModel.selectedSection == .conversations)

        viewModel.selectSection(.general)
        #expect(viewModel.selectedSection == .general)
    }
}

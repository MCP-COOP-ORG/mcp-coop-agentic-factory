//
//  SettingsViewModelTests.swift
//  agentic-factoryTests
//  Features/Settings/ViewModels
//  Модульные тесты стейт-машины модального окна настроек (SettingsViewModel — AC-8)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SettingsViewModel Tests")
@MainActor
struct SettingsViewModelTests {
    private static let sampleProjectPath = "/tmp/agentic-project"
    private static let sampleProjectName = "agentic-project"

    @Test("Builds ordered sidebar groups for Settings, empty or populated Projects, and Not in Project")
    func sidebarGroupsStructure() {
        let viewModel = SettingsViewModel()

        #expect(viewModel.sidebarGroups == [
            SettingsSidebarGroup(kind: .settings, sections: [.general, .appearance, .models, .connectors]),
            SettingsSidebarGroup(kind: .projects, sections: []),
            SettingsSidebarGroup(kind: .notInProject, sections: [.conversations])
        ])

        let projectConfig = ProjectResourceConfig(
            name: Self.sampleProjectName,
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleProjectPath, isDirectory: true)
        )
        let projectViewModel = SettingsViewModel(
            initialSection: .project(projectConfig),
            projects: [projectConfig]
        )
        #expect(projectViewModel.selectedSection == .project(projectConfig))
        #expect(projectViewModel.sidebarGroups == [
            SettingsSidebarGroup(kind: .settings, sections: [.general, .appearance, .models, .connectors]),
            SettingsSidebarGroup(kind: .projects, sections: [.project(projectConfig)]),
            SettingsSidebarGroup(kind: .notInProject, sections: [.conversations])
        ])
    }

    @Test("Defaults to General section and switches between General, Appearance, Models, Conversations, and Project")
    func defaultAndSelection() {
        let viewModel = SettingsViewModel()
        #expect(viewModel.selectedSection == .general)

        viewModel.selectSection(.appearance)
        #expect(viewModel.selectedSection == .appearance)

        viewModel.selectSection(.models)
        #expect(viewModel.selectedSection == .models)

        viewModel.selectSection(.conversations)
        #expect(viewModel.selectedSection == .conversations)

        viewModel.selectSection(.general)
        #expect(viewModel.selectedSection == .general)
    }

    @Test("AC-13: Preserves selected .project section and refreshes embedded ProjectResourceConfig when isTrusted changes")
    func preservesSelectedProjectSectionWhenProjectTrustChanges() {
        let untrustedProject = ProjectResourceConfig(
            name: Self.sampleProjectName,
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleProjectPath, isDirectory: true),
            isTrusted: false
        )
        let viewModel = SettingsViewModel(
            initialSection: .project(untrustedProject),
            projects: [untrustedProject]
        )

        #expect(viewModel.selectedSection == .project(untrustedProject))

        var trustedProject = untrustedProject
        trustedProject.isTrusted = true
        viewModel.projects = [trustedProject]

        #expect(viewModel.selectedSection == .project(trustedProject))
        if case let .project(selectedProject) = viewModel.selectedSection {
            #expect(selectedProject.id == untrustedProject.id)
            #expect(selectedProject.isTrusted)
        } else {
            Issue.record("Expected selectedSection to stay on .project after toggling isTrusted")
        }
    }
}

//
//  SettingsSectionTests.swift
//  agentic-factoryTests
//  Features/Settings/Models
//  Модульные тесты подгрупп и разделов настроек, включая динамические разделы подключённых проектов (SettingsSidebarGroupKind / SettingsSection — AC-8)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SettingsSection Tests")
@MainActor
struct SettingsSectionTests {
    private static let sampleProjectPath = "/tmp/sample-project"
    private static let sampleProjectName = "sample-project"

    @Test("Provides localized titles and accessibility identifiers for all sidebar group kinds")
    func groupKindProperties() {
        #expect(SettingsSidebarGroupKind.allCases == [.settings, .projects, .notInProject])

        #expect(SettingsSidebarGroupKind.settings.id == SettingsSidebarGroupKind.settings.rawValue)
        #expect(SettingsSidebarGroupKind.settings.title == AppStrings.settingsTitle)
        #expect(SettingsSidebarGroupKind.settings.headerAccessibilityID == AppAccessibilityIDs.settingsGroupHeaderSettings)

        #expect(SettingsSidebarGroupKind.projects.id == SettingsSidebarGroupKind.projects.rawValue)
        #expect(SettingsSidebarGroupKind.projects.title == AppStrings.projectsSectionTitle)
        #expect(SettingsSidebarGroupKind.projects.headerAccessibilityID == AppAccessibilityIDs.settingsGroupHeaderProjects)

        #expect(SettingsSidebarGroupKind.notInProject.id == SettingsSidebarGroupKind.notInProject.rawValue)
        #expect(SettingsSidebarGroupKind.notInProject.title == AppStrings.settingsNotInProjectGroupTitle)
        #expect(SettingsSidebarGroupKind.notInProject.headerAccessibilityID == AppAccessibilityIDs.settingsGroupHeaderNotInProject)
    }

    @Test("Provides localized titles, subtitles, group assignments, and accessibility identifiers for static and dynamic project sections")
    func sectionProperties() {
        #expect(SettingsSection.allCases == [.general, .appearance, .models, .connectors, .conversations])

        #expect(SettingsSection.general.id == SettingsSection.general.rawValue)
        #expect(SettingsSection.general.group == .settings)
        #expect(SettingsSection.general.title == AppStrings.settingsGeneralTitle)
        #expect(SettingsSection.general.subtitle == AppStrings.settingsGeneralSubtitle)
        #expect(SettingsSection.general.navigationAccessibilityID == AppAccessibilityIDs.settingsNavGeneral)
        #expect(SettingsSection.general.pageTitleAccessibilityID == AppAccessibilityIDs.settingsGeneralTitle)

        #expect(SettingsSection.appearance.id == SettingsSection.appearance.rawValue)
        #expect(SettingsSection.appearance.group == .settings)
        #expect(SettingsSection.appearance.title == AppStrings.settingsAppearanceTitle)
        #expect(SettingsSection.appearance.subtitle == AppStrings.settingsAppearanceSubtitle)
        #expect(SettingsSection.appearance.navigationAccessibilityID == AppAccessibilityIDs.settingsNavAppearance)
        #expect(SettingsSection.appearance.pageTitleAccessibilityID == AppAccessibilityIDs.settingsAppearanceTitle)

        #expect(SettingsSection.models.id == SettingsSection.models.rawValue)
        #expect(SettingsSection.models.group == .settings)
        #expect(SettingsSection.models.title == AppStrings.settingsModelsTitle)
        #expect(SettingsSection.models.subtitle == AppStrings.settingsModelsSubtitle)
        #expect(SettingsSection.models.navigationAccessibilityID == AppAccessibilityIDs.settingsNavModels)
        #expect(SettingsSection.models.pageTitleAccessibilityID == AppAccessibilityIDs.settingsModelsTitle)

        #expect(SettingsSection.connectors.id == SettingsSection.connectors.rawValue)
        #expect(SettingsSection.connectors.group == .settings)
        #expect(SettingsSection.connectors.title == AppStrings.settingsConnectorsTitle)
        #expect(SettingsSection.connectors.subtitle == AppStrings.settingsConnectorsSubtitle)
        #expect(SettingsSection.connectors.navigationAccessibilityID == AppAccessibilityIDs.settingsNavConnectors)
        #expect(SettingsSection.connectors.pageTitleAccessibilityID == AppAccessibilityIDs.settingsConnectorsTitle)

        #expect(SettingsSection.conversations.id == SettingsSection.conversations.rawValue)
        #expect(SettingsSection.conversations.group == .notInProject)
        #expect(SettingsSection.conversations.title == AppStrings.conversationsSectionTitle)
        #expect(SettingsSection.conversations.subtitle == AppStrings.settingsConversationsSubtitle)
        #expect(SettingsSection.conversations.navigationAccessibilityID == AppAccessibilityIDs.settingsNavConversations)
        #expect(SettingsSection.conversations.pageTitleAccessibilityID == AppAccessibilityIDs.settingsConversationsTitle)

        let projectConfig = ProjectResourceConfig(
            name: Self.sampleProjectName,
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleProjectPath, isDirectory: true)
        )
        let projectSection = SettingsSection.project(projectConfig)
        #expect(projectSection.group == .projects)
        #expect(projectSection.title == Self.sampleProjectName)
        #expect(projectSection.subtitle == AppStrings.settingsProjectSubtitle)
        #expect(projectSection.navigationAccessibilityID == AppAccessibilityIDs.settingsNavProject(id: projectConfig.id.uuidString))
        #expect(projectSection.pageTitleAccessibilityID == AppAccessibilityIDs.settingsProjectTitle(id: projectConfig.id.uuidString))
    }
}

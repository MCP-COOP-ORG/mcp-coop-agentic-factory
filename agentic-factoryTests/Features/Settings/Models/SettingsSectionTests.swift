//
//  SettingsSectionTests.swift
//  agentic-factoryTests
//  Features/Settings/Models
//  Модульные тесты подгрупп и разделов настроек (SettingsSidebarGroupKind / SettingsSection)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SettingsSection Tests")
@MainActor
struct SettingsSectionTests {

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

    @Test("Provides localized titles, subtitles, group assignments, and accessibility identifiers for all sections")
    func sectionProperties() {
        #expect(SettingsSection.allCases == [.general, .appearance, .conversations])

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

        #expect(SettingsSection.conversations.id == SettingsSection.conversations.rawValue)
        #expect(SettingsSection.conversations.group == .notInProject)
        #expect(SettingsSection.conversations.title == AppStrings.conversationsSectionTitle)
        #expect(SettingsSection.conversations.subtitle == AppStrings.settingsConversationsSubtitle)
        #expect(SettingsSection.conversations.navigationAccessibilityID == AppAccessibilityIDs.settingsNavConversations)
        #expect(SettingsSection.conversations.pageTitleAccessibilityID == AppAccessibilityIDs.settingsConversationsTitle)
    }
}

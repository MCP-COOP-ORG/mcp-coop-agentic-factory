//
//  SettingsSectionTests.swift
//  agentic-factoryTests
//  Features/Settings/Models
//  Модульные тесты перечисления разделов настроек (SettingsSection)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SettingsSection Tests")
@MainActor
struct SettingsSectionTests {

    @Test("Provides localized titles, subtitles, and accessibility identifiers for General and Appearance sections")
    func sectionProperties() {
        #expect(SettingsSection.allCases == [.general, .appearance])

        #expect(SettingsSection.general.id == SettingsSection.general.rawValue)
        #expect(SettingsSection.general.title == AppStrings.settingsGeneralTitle)
        #expect(SettingsSection.general.subtitle == AppStrings.settingsGeneralSubtitle)
        #expect(SettingsSection.general.navigationAccessibilityID == AppAccessibilityIDs.settingsNavGeneral)
        #expect(SettingsSection.general.pageTitleAccessibilityID == AppAccessibilityIDs.settingsGeneralTitle)

        #expect(SettingsSection.appearance.id == SettingsSection.appearance.rawValue)
        #expect(SettingsSection.appearance.title == AppStrings.settingsAppearanceTitle)
        #expect(SettingsSection.appearance.subtitle == AppStrings.settingsAppearanceSubtitle)
        #expect(SettingsSection.appearance.navigationAccessibilityID == AppAccessibilityIDs.settingsNavAppearance)
        #expect(SettingsSection.appearance.pageTitleAccessibilityID == AppAccessibilityIDs.settingsAppearanceTitle)
    }
}

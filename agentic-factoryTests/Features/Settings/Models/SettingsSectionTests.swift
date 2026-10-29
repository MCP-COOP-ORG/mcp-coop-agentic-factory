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

    @Test("Provides localized titles, subtitles, and accessibility identifiers for Appearance section")
    func appearanceSectionProperties() {
        #expect(SettingsSection.allCases == [.appearance])
        #expect(SettingsSection.appearance.id == SettingsSection.appearance.rawValue)
        #expect(SettingsSection.appearance.title == AppStrings.settingsAppearanceTitle)
        #expect(SettingsSection.appearance.subtitle == AppStrings.settingsAppearanceSubtitle)
        #expect(SettingsSection.appearance.navigationAccessibilityID == AppAccessibilityIDs.settingsNavAppearance)
    }
}

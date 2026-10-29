//
//  AppearanceSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент вкладки настроек «Appearance» (выбор темы оформления и языка интерфейса)
//

import SwiftUI

/// Представление контента раздела настроек «Appearance»:
/// карточка выбора визуальной темы и системного дропдауна выбора языка.
/// Шапка раздела рендерится централизованно через `SettingsPageHeaderView` в `SettingsModalView`.
struct AppearanceSettingsView: View {
    @Bindable var themeManager: ThemeManager
    @Bindable var languageManager: LanguageManager

    var body: some View {
        SettingsSectionCardView {
            SettingsRowView(title: AppStrings.settingsThemeLabel) {
                ThemeModePickerView(selectedTheme: $themeManager.currentType)
            }

            AppDivider(.horizontal)

            SettingsRowView(title: AppStrings.settingsLanguageLabel) {
                Picker(AppStrings.settingsLanguageLabel, selection: $languageManager.currentLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title)
                            .tag(language)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier(AppAccessibilityIDs.settingsLanguagePicker)
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
        SettingsPageHeaderView(section: .appearance)
        AppearanceSettingsView(
            themeManager: ThemeManager.shared,
            languageManager: LanguageManager.shared
        )
    }
    .padding(theme.dimensions.settingsContentPadding)
    .frame(width: theme.dimensions.settingsMinWidth)
    .background(theme.surfaceContent)
    .appTheme(theme)
}

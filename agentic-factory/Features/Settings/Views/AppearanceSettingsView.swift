//
//  AppearanceSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Вкладка настроек «Appearance» (выбор темы оформления и языка интерфейса)
//

import SwiftUI

/// Представление раздела настроек «Appearance»:
/// включает шапку раздела, переключатель визуальной темы и системный дропдаун выбора языка.
struct AppearanceSettingsView: View {
    @Bindable var themeManager: ThemeManager
    @Bindable var languageManager: LanguageManager
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
            // Шапка раздела Appearance
            VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
                Text(AppStrings.settingsAppearanceTitle)
                    .font(theme.typography.pageTitle)
                    .foregroundStyle(theme.textPrimary)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsAppearanceTitle)

                Text(AppStrings.settingsAppearanceSubtitle)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textSecondary)
            }

            // Карточка настроек Appearance (Theme + Language)
            SettingsSectionCardView(title: AppStrings.settingsAppearanceTitle) {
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
}

#Preview {
    let theme = WarmGraphiteTheme()
    return AppearanceSettingsView(
        themeManager: ThemeManager.shared,
        languageManager: LanguageManager.shared
    )
    .padding(theme.dimensions.settingsContentPadding)
    .frame(width: theme.dimensions.settingsMinWidth)
    .background(theme.surfaceContent)
    .appTheme(theme)
}

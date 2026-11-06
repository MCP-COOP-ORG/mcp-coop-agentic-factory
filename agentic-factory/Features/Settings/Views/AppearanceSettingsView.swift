//
//  AppearanceSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент вкладки настроек «Appearance» (выбор темы оформления, языка интерфейса и внешней среды разработки)
//

import SwiftUI

/// Представление контента раздела настроек «Appearance»:
/// карточка выбора визуальной темы, системного дропдауна выбора языка и меню выбора внешней IDE (`AC-6`).
/// Шапка раздела рендерится централизованно через `SettingsPageHeaderView` в `SettingsModalView`.
@MainActor
struct AppearanceSettingsView: View {
    @Bindable var themeManager: ThemeManager
    @Bindable var languageManager: LanguageManager
    var profileStore: any AppProfileStoring
    var systemService: any WorkspaceSystemIntegrating

    @State private var selectedIDE: ExternalIDESelection?
    @State private var installedIDEs: [ExternalIDESelection] = []

    init(
        themeManager: ThemeManager,
        languageManager: LanguageManager,
        profileStore: (any AppProfileStoring)? = nil,
        systemService: (any WorkspaceSystemIntegrating)? = nil
    ) {
        let resolvedProfileStore = profileStore ?? AppProfileStore.shared
        let resolvedSystemService = systemService ?? MacOSWorkspaceSystemService()
        self.themeManager = themeManager
        self.languageManager = languageManager
        self.profileStore = resolvedProfileStore
        self.systemService = resolvedSystemService
        self._selectedIDE = State(initialValue: resolvedProfileStore.externalIDE)
        self._installedIDEs = State(initialValue: resolvedSystemService.detectInstalledIDEs())
    }

    /// Список сред разработки для отображения: обнаруженные установленные IDE
    /// плюс текущая кастомная среда (если она была выбрана пользователем и отсутствует в стандартном списке).
    private var displayedIDEs: [ExternalIDESelection] {
        var items = installedIDEs
        if let selectedIDE, !items.contains(where: { $0.applicationPath == selectedIDE.applicationPath }) {
            items.append(selectedIDE)
        }
        return items
    }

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

            AppDivider(.horizontal)

            SettingsRowView(title: AppStrings.settingsExternalIDELabel) {
                Menu {
                    Button(action: selectNone) {
                        if selectedIDE == nil {
                            Label(AppStrings.settingsExternalIDENone, systemImage: AppSymbols.checkmark)
                        } else {
                            Text(AppStrings.settingsExternalIDENone)
                        }
                    }

                    ForEach(displayedIDEs) { ide in
                        Button(action: { selectIDE(ide) }) {
                            if selectedIDE?.applicationPath == ide.applicationPath {
                                Label(ide.displayName, systemImage: AppSymbols.checkmark)
                            } else {
                                Text(ide.displayName)
                            }
                        }
                    }

                    Divider()

                    Button(AppStrings.settingsExternalIDEChooseApp) {
                        chooseCustomApplication()
                    }
                } label: {
                    Text(selectedIDE?.displayName ?? AppStrings.settingsExternalIDENone)
                }
                .fixedSize()
                .accessibilityIdentifier(AppAccessibilityIDs.settingsExternalIDEPicker)
            }
        }
        .onAppear {
            refreshState()
        }
    }

    private func selectNone() {
        selectedIDE = nil
        profileStore.externalIDE = nil
    }

    private func selectIDE(_ ide: ExternalIDESelection) {
        selectedIDE = ide
        profileStore.externalIDE = ide
    }

    private func chooseCustomApplication() {
        if let picked = systemService.pickExternalIDEApplication() {
            selectedIDE = picked
            profileStore.externalIDE = picked
        }
    }

    private func refreshState() {
        selectedIDE = profileStore.externalIDE
        installedIDEs = systemService.detectInstalledIDEs()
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

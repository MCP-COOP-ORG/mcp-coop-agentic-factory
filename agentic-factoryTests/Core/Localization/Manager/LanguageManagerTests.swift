//
//  LanguageManagerTests.swift
//  agentic-factoryTests
//  Core/Localization/Manager
//  Модульные тесты реактивного менеджера локализации (LanguageManager)
//

import Testing
import Foundation
@testable import MCP_Coop_Agentic_Factory

@Suite("LanguageManager Tests", .serialized)
@MainActor
struct LanguageManagerTests {

    @Test("Defaults to system language mode and resolves locales for English and Russian")
    func localeAndBundleResolution() {
        let manager = LanguageManager(defaultLanguage: .system)
        #expect(manager.currentLanguage == .system)

        manager.currentLanguage = .english
        #expect(manager.activeLocale.identifier == AppLanguage.english.rawValue)

        manager.currentLanguage = .russian
        #expect(manager.activeLocale.identifier == AppLanguage.russian.rawValue)
    }

    @Test("Persists and restores selected language via AppProfileStore")
    func profilePersistence() {
        AppProfileStore.withIsolatedTestStore { _, store in
            let manager = LanguageManager(profileStore: store)
            #expect(manager.currentLanguage == .system)

            manager.currentLanguage = .russian
            #expect(store.language == .russian)

            let restoredManager = LanguageManager(profileStore: store)
            #expect(restoredManager.currentLanguage == .russian)
        }
    }

    @Test("Dynamically switches AppStrings between English and Russian without restart")
    func dynamicStringSwitching() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        // Проверяем принудительный английский язык (en)
        shared.currentLanguage = .english
        #expect(AppStrings.projectsSectionTitle == "Projects")
        #expect(AppStrings.conversationsSectionTitle == "Conversations")
        #expect(AppStrings.searchPlaceholder == "Search")
        #expect(AppStrings.settingsTitle == "Settings")
        #expect(AppStrings.settingsNotInProjectGroupTitle == "Not in Project")
        #expect(AppStrings.settingsGeneralTitle == "General")
        #expect(AppStrings.settingsAppearanceTitle == "Appearance")
        #expect(AppStrings.settingsThemeLabel == "Theme")
        #expect(AppStrings.settingsLanguageLabel == "Language")
        #expect(AppStrings.detailEmptyPrompt == "Select an item")
        #expect(AppStrings.detailDefaultProjectTitle == "Project-1")
        #expect(AppStrings.detailPipelineTitle == "Pipeline")

        // Проверяем принудительный русский язык (ru)
        shared.currentLanguage = .russian
        #expect(AppStrings.projectsSectionTitle == "Проекты")
        #expect(AppStrings.conversationsSectionTitle == "Диалоги")
        #expect(AppStrings.searchPlaceholder == "Поиск")
        #expect(AppStrings.settingsTitle == "Настройки")
        #expect(AppStrings.settingsNotInProjectGroupTitle == "Вне проекта")
        #expect(AppStrings.settingsGeneralTitle == "Общие")
        #expect(AppStrings.settingsAppearanceTitle == "Оформление")
        #expect(AppStrings.settingsThemeLabel == "Тема")
        #expect(AppStrings.settingsLanguageLabel == "Язык")
        #expect(AppStrings.detailEmptyPrompt == "Выберите элемент")
        #expect(AppStrings.detailDefaultProjectTitle == "Проект-1")
        #expect(AppStrings.detailPipelineTitle == "Пайплайн")
    }
}

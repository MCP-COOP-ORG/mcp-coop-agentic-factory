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
        #expect(AppStrings.detailEmptyPrompt == "Select an item")

        // Проверяем принудительный русский язык (ru)
        shared.currentLanguage = .russian
        #expect(AppStrings.projectsSectionTitle == "Проекты")
        #expect(AppStrings.conversationsSectionTitle == "Диалоги")
        #expect(AppStrings.searchPlaceholder == "Поиск")
        #expect(AppStrings.settingsTitle == "Настройки")
        #expect(AppStrings.detailEmptyPrompt == "Выберите элемент")
    }
}

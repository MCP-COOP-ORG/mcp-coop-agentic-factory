//
//  AppLanguageTests.swift
//  agentic-factoryTests
//  Core/Localization/Models
//  Модульные тесты перечисления поддерживаемых языков (AppLanguage)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AppLanguage Tests")
@MainActor
struct AppLanguageTests {

    @Test("Provides expected BCP 47 identifiers and localized titles from AppStrings tokens")
    func identifiersAndTitles() {
        #expect(AppLanguage.allCases.count == 3)

        #expect(AppLanguage.system.id == AppLanguage.system.rawValue)
        #expect(AppLanguage.system.localeIdentifier == nil)
        #expect(AppLanguage.system.title == AppStrings.languageSystemTitle)

        #expect(AppLanguage.english.id == AppLanguage.english.rawValue)
        #expect(AppLanguage.english.localeIdentifier == AppLanguage.english.rawValue)
        #expect(AppLanguage.english.title == AppStrings.languageEnglishTitle)

        #expect(AppLanguage.russian.id == AppLanguage.russian.rawValue)
        #expect(AppLanguage.russian.localeIdentifier == AppLanguage.russian.rawValue)
        #expect(AppLanguage.russian.title == AppStrings.languageRussianTitle)
    }
}

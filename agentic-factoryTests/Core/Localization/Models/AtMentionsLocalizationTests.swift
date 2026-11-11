//
//  AtMentionsLocalizationTests.swift
//  agentic-factoryTests
//  Core/Localization/Models
//  Модульные тесты локализации (RU/EN) и дизайн-токенов подсистемы @-меншенов (SDD AC-1..AC-8 / Swift Testing / Zero Magic)
//

import Testing
import Foundation
@testable import MCP_Coop_Agentic_Factory

@Suite("At-Mentions Localization & Presentation Tests", .serialized)
@MainActor
struct AtMentionsLocalizationTests {

    @Test("All 25 @-mention localization keys return non-empty strings in English and Russian")
    func dynamicAtMentionsLocalizationSwitchingENAndRU() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        for language in [AppLanguage.english, AppLanguage.russian] {
            shared.currentLanguage = language

            // 1. Общие строки палитры и плашек
            let headerHint = AppStrings.atMentionPaletteHeaderHint
            #expect(!headerHint.isEmpty)
            #expect(!headerHint.contains("workspace.atMention."))

            let categoryHint = AppStrings.atMentionPaletteCategoryHeaderHint(categoryTitle: "TestCategory")
            #expect(!categoryHint.isEmpty)
            #expect(categoryHint.contains("TestCategory"))
            #expect(!categoryHint.contains("workspace.atMention."))

            let backTitle = AppStrings.atMentionPaletteBackToAllTitle
            #expect(!backTitle.isEmpty)
            #expect(!backTitle.contains("workspace.atMention."))

            let priorityLabel = AppStrings.atMentionPalettePrioritySectionLabel
            #expect(!priorityLabel.isEmpty)
            #expect(!priorityLabel.contains("workspace.atMention."))

            let emptyTitle = AppStrings.atMentionPaletteEmptyTitle
            #expect(!emptyTitle.isEmpty)
            #expect(!emptyTitle.contains("workspace.atMention."))

            let removeTooltip = AppStrings.atMentionRemoveChipTooltip
            #expect(!removeTooltip.isEmpty)
            #expect(!removeTooltip.contains("workspace.atMention."))

            // 2. Локализованные названия и описания всех 7 контуров
            for category in AtMentionCategoryKind.allCases {
                let title = category.localizedTitle
                let summary = category.localizedSummary

                #expect(!title.isEmpty, "Title for \(category.rawValue) in \(language.rawValue) must not be empty")
                #expect(!title.contains("workspace.atMention."), "Title must be translated, not raw key")
                #expect(!summary.isEmpty, "Summary for \(category.rawValue) in \(language.rawValue) must not be empty")
                #expect(!summary.contains("workspace.atMention."), "Summary must be translated, not raw key")
            }

            // 3. Строки предупреждений рантайма (AC-7)
            let symlinkWarn = AppStrings.runtimeAtMentionSymlinkBlockedWarning(path: "/tmp/escape_link")
            #expect(symlinkWarn.contains("/tmp/escape_link"))
            #expect(!symlinkWarn.contains("runtime.atMention."))

            let protectedWarn = AppStrings.runtimeAtMentionProtectedBlockedWarning(path: ".env.production")
            #expect(protectedWarn.contains(".env.production"))
            #expect(!protectedWarn.contains("runtime.atMention."))

            let notFoundWarn = AppStrings.runtimeAtMentionNotFoundWarning(token: "missing_file.swift")
            #expect(notFoundWarn.contains("missing_file.swift"))
            #expect(!notFoundWarn.contains("runtime.atMention."))

            let readFailedWarn = AppStrings.runtimeAtMentionReadFailedWarning(path: "corrupted.bin", reason: "I/O error")
            #expect(readFailedWarn.contains("corrupted.bin"))
            #expect(readFailedWarn.contains("I/O error"))
            #expect(!readFailedWarn.contains("runtime.atMention."))

            let budgetWarn = AppStrings.runtimeAtMentionBudgetExceededWarning(token: "huge_log.txt", tokens: 8500)
            #expect(budgetWarn.contains("huge_log.txt"))
            #expect(budgetWarn.contains("8500"))
            #expect(!budgetWarn.contains("runtime.atMention."))
        }

        // Проверяем различие переводов между English и Russian для заголовков категорий
        shared.currentLanguage = .english
        let enTitles = AtMentionCategoryKind.allCases.map(\.localizedTitle)
        let enHeader = AppStrings.atMentionPaletteHeaderHint

        shared.currentLanguage = .russian
        let ruTitles = AtMentionCategoryKind.allCases.map(\.localizedTitle)
        let ruHeader = AppStrings.atMentionPaletteHeaderHint

        #expect(enHeader != ruHeader, "Header hint must be distinct in RU vs EN")
        for index in AtMentionCategoryKind.allCases.indices {
            #expect(enTitles[index] != ruTitles[index], "Category title must be distinct in RU vs EN")
        }
    }

    @Test("All 7 categories and 8 badges provide valid SF Symbols and semantic theme colors")
    func atMentionPresentationDesignTokens() {
        let warmTheme = WarmGraphiteTheme()
        let lightTheme = LightTheme()

        // Все 7 категорий
        #expect(AtMentionCategoryKind.allCases.count == 7)
        for category in AtMentionCategoryKind.allCases {
            #expect(!category.systemImage.isEmpty, "Category \(category.rawValue) must have valid SF Symbol")
            _ = category.accentColor(in: warmTheme)
            _ = category.accentColor(in: lightTheme)
            _ = warmTheme.atMentionCategoryColor(for: category)
        }

        // Все 8 бейджей
        #expect(AtMentionBadgeKind.allCases.count == 8)
        for badge in AtMentionBadgeKind.allCases {
            #expect(!badge.systemImage.isEmpty, "Badge \(badge.rawValue) must have valid SF Symbol")
            _ = badge.accentColor(in: warmTheme)
            _ = badge.accentColor(in: lightTheme)
            _ = warmTheme.atMentionBadgeColor(for: badge)
        }
    }
}

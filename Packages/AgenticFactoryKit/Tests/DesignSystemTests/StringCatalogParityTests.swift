// ABOUTME: DesignSystemTests/StringCatalogParityTests.swift
// ROLE: Проверка компиляции en/ru .lproj-бандлов в Bundle.module, паритета ключей каталога и контрактов доступности/фокуса.
// BOUNDARIES: Запрещены обращения к Bundle.main и сетевым/файловым сайд-эффектам вне Bundle.module.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Слайс 3A.1)

import Domain
import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

@Suite("DesignSystem String Catalog & Accessibility Contracts")
struct StringCatalogParityTests {
    private enum Tokens {
        static let englishCode = "en"
        static let russianCode = "ru"
        static let lprojExtension = "lproj"
        static let stringsFileName = "Localizable"
        static let stringsExtension = "strings"
        static let cyrillicPattern = "\\p{Cyrillic}"
        static let missingSentinel = "__MISSING_LOCALIZED_VALUE__"
        static let allowedIdenticalTechnicalKeys: Set<String> = [
            "inspector.changes.unpushed.pushButton.title",
            "settings.connectors.field.args.placeholder",
            "settings.connectors.field.envKeys.placeholder",
            "settings.models.field.apiKeyPlaceholder",
            "workspace.browserHandoff.subtitleFormat",
            "workspace.checkout.scratch.badge",
            "workspace.subagent.controlCard.titleFormat",
            "workspace.subagent.models.loopTitle",
            "domain.ide.xcode.title",
            "domain.ide.cursor.title",
            "domain.ide.vsCode.title",
            "domain.ide.windsurf.title",
            "domain.ide.zed.title",
            "domain.ide.antigravity.title"
        ]
    }

    @Test("Bundle.module exposes non-empty compiled en.lproj and ru.lproj catalogs with full key parity")
    func bundleModuleExposesBilingualCatalogParity() throws {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let enBundlePath = try #require(enManager.activeBundle.bundlePath as String?)
        let ruBundlePath = try #require(ruManager.activeBundle.bundlePath as String?)
        #expect(enBundlePath.hasSuffix("\(Tokens.englishCode).\(Tokens.lprojExtension)"))
        #expect(ruBundlePath.hasSuffix("\(Tokens.russianCode).\(Tokens.lprojExtension)"))
        #expect(enBundlePath != ruBundlePath)

        let enStringsURL = try #require(
            enManager.activeBundle.url(forResource: Tokens.stringsFileName, withExtension: Tokens.stringsExtension)
        )
        let ruStringsURL = try #require(
            ruManager.activeBundle.url(forResource: Tokens.stringsFileName, withExtension: Tokens.stringsExtension)
        )

        let enDict = try #require(NSDictionary(contentsOf: enStringsURL) as? [String: String])
        let ruDict = try #require(NSDictionary(contentsOf: ruStringsURL) as? [String: String])

        #expect(enDict.count >= 500)
        #expect(Set(enDict.keys) == Set(ruDict.keys))

        for (key, enValue) in enDict {
            let ruValue = try #require(ruDict[key])
            #expect(!enValue.isEmpty, "Empty EN value for key: \(key)")
            #expect(!ruValue.isEmpty, "Empty RU value for key: \(key)")
            if !Tokens.allowedIdenticalTechnicalKeys.contains(key) {
                #expect(
                    ruValue.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil,
                    "Expected Cyrillic translation in RU for key: \(key) (got: \(ruValue))"
                )
            }
        }
    }

    @Test("AppStrings.Smoke and language titles resolve distinct EN and Cyrillic RU strings")
    func smokeAndLanguageStringsParity() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        for code in AppLanguageCode.allCases {
            let enTitle = AppStrings.languageTitle(code, manager: en)
            let ruTitle = AppStrings.languageTitle(code, manager: ru)
            #expect(!enTitle.isEmpty)
            #expect(!ruTitle.isEmpty)
            #expect(enTitle != ruTitle)
            #expect(ruTitle.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }

        let smokePairs: [(String, String)] = [
            (AppStrings.Smoke.title(manager: en), AppStrings.Smoke.title(manager: ru)),
            (AppStrings.Smoke.subtitle(manager: en), AppStrings.Smoke.subtitle(manager: ru)),
            (AppStrings.Smoke.modelsCountFormat(manager: en), AppStrings.Smoke.modelsCountFormat(manager: ru)),
            (AppStrings.Smoke.projectsCountFormat(manager: en), AppStrings.Smoke.projectsCountFormat(manager: ru)),
            (AppStrings.Smoke.sessionsCountFormat(manager: en), AppStrings.Smoke.sessionsCountFormat(manager: ru)),
            (AppStrings.Smoke.activeLocaleFormat(manager: en), AppStrings.Smoke.activeLocaleFormat(manager: ru)),
            (AppStrings.Smoke.modelsCount(3, manager: en), AppStrings.Smoke.modelsCount(3, manager: ru)),
            (AppStrings.Smoke.projectsCount(2, manager: en), AppStrings.Smoke.projectsCount(2, manager: ru)),
            (AppStrings.Smoke.sessionsCount(5, manager: en), AppStrings.Smoke.sessionsCount(5, manager: ru)),
            (AppStrings.Smoke.activeLocale("ru", manager: en), AppStrings.Smoke.activeLocale("ru", manager: ru)),
            (AppStrings.Smoke.switchEnglish(manager: en), AppStrings.Smoke.switchEnglish(manager: ru)),
            (AppStrings.Smoke.switchRussian(manager: en), AppStrings.Smoke.switchRussian(manager: ru)),
            (AppStrings.Smoke.createScratchSession(manager: en), AppStrings.Smoke.createScratchSession(manager: ru)),
            (AppStrings.Smoke.statusReady(manager: en), AppStrings.Smoke.statusReady(manager: ru))
        ]

        for (enText, ruText) in smokePairs {
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(enText != Tokens.missingSentinel)
            #expect(ruText.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test("AppAccessibilityIDs, AppShortcuts, and FocusedValues responder contracts remain deterministic")
    func accessibilityAndFocusContracts() {
        #expect(AppAccessibilityIDs.Smoke.rootContainer == "af.smoke.rootContainer")
        #expect(AppAccessibilityIDs.Smoke.languageSegmentEnglish == "af.smoke.languageSegment.en")
        #expect(AppAccessibilityIDs.Smoke.languageSegmentRussian == "af.smoke.languageSegment.ru")
        #expect(AppAccessibilityIDs.Smoke.createScratchButton == "af.smoke.createScratchButton")
        #expect(AppAccessibilityIDs.Smoke.metricsSummaryLabel == "af.smoke.metricsSummaryLabel")
        #expect(AppAccessibilityIDs.Smoke.activeLocaleLabel == "af.smoke.activeLocaleLabel")

        #expect(AppAccessibilityIDs.sanitizedComponent("  Claude 4.5 / Sonnet! ") == "claude-4-5-sonnet")
        #expect(AppAccessibilityIDs.sanitizedComponent("___") == "item")
        #expect(AppAccessibilityIDs.Smoke.sessionRow("Session #42") == "af.smoke.sessionRow.session-42")

        #expect(AppShortcuts.newSessionKey == KeyEquivalent("n"))
        #expect(AppShortcuts.searchKey == KeyEquivalent("f"))
        #expect(AppShortcuts.settingsKey == KeyEquivalent(","))
        #expect(AppShortcuts.toggleBottomDockKey == KeyEquivalent("j"))

        AppWindowFocus.resignKeyWindowFirstResponder()

        final class ResponderSpy: NavigationSearchCommandHandling, BottomDockCommandHandling {
            var didFocus = false
            var didUnfocus = false
            var didToggleDock = false

            func focusSearch() { didFocus = true }
            func unfocusSearch() { didUnfocus = true }
            func toggleBottomInputMode() { didToggleDock = true }
        }

        let spy = ResponderSpy()
        let searchKeyPath: WritableKeyPath<FocusedValues, (any NavigationSearchCommandHandling)?> = \.navigationSearchHandler
        let dockKeyPath: WritableKeyPath<FocusedValues, (any BottomDockCommandHandling)?> = \.bottomDockHandler
        _ = EmptyView()
            .focusedSceneValue(searchKeyPath, spy)
            .focusedSceneValue(dockKeyPath, spy)

        let searchHandler: any NavigationSearchCommandHandling = spy
        let dockHandler: any BottomDockCommandHandling = spy
        searchHandler.focusSearch()
        searchHandler.unfocusSearch()
        dockHandler.toggleBottomInputMode()

        #expect(spy.didFocus)
        #expect(spy.didUnfocus)
        #expect(spy.didToggleDock)
    }
}

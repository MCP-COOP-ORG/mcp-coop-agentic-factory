// ABOUTME: DesignSystemTests/StringCatalogParityTests.swift
// ROLE: Проверка компиляции en/ru .lproj-бандлов в Bundle.module, паритета ключей каталога и контрактов доступности/фокуса.
// BOUNDARIES: Запрещены обращения к Bundle.main и сетевым/файловым сайд-эффектам вне Bundle.module.
// CONTEXT: Тестовый сьют DesignSystemTests пакета AgenticFactoryKit.

@testable import DesignSystem
import Domain
import Foundation
import SwiftUI
import Testing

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
            "domain.ide.antigravity.title",
            "telemetry.chart.activeTurnBadge",
            "telemetry.common.dashPlaceholder",
            "telemetry.tooltip.ttft"
        ]
    }

    @Test
    func `Bundle.module exposes non-empty compiled en.lproj and ru.lproj catalogs with full key parity`() throws {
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

    @Test
    func `AppStrings.Smoke and language titles resolve distinct EN and Cyrillic RU strings`() {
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

        let shellAndDesignSystemPairs: [(String, String)] = [
            (AppStrings.DesignSystem.title(manager: en), AppStrings.DesignSystem.title(manager: ru)),
            (AppStrings.DesignSystem.subtitle(manager: en), AppStrings.DesignSystem.subtitle(manager: ru)),
            (AppStrings.Modal.escalationTitle(manager: en), AppStrings.Modal.escalationTitle(manager: ru)),
            (AppStrings.Modal.closeButton(manager: en), AppStrings.Modal.closeButton(manager: ru)),
            (AppStrings.centerMainTabTitle(.chat, manager: en), AppStrings.centerMainTabTitle(.chat, manager: ru)),
            (AppStrings.sidebarTabTitle(.projects, manager: en), AppStrings.sidebarTabTitle(.projects, manager: ru)),
            (AppStrings.sidebarTabTitle(.logs, manager: en), AppStrings.sidebarTabTitle(.logs, manager: ru))
        ]

        for (enText, ruText) in shellAndDesignSystemPairs {
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(enText != Tokens.missingSentinel)
            #expect(ruText.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test
    func `AppAccessibilityIDs, AppShortcuts, and FocusedValues responder contracts remain deterministic`() {
        #expect(AppAccessibilityIDs.Shell.workbenchRoot == "af.shell.workbenchRoot")
        #expect(AppAccessibilityIDs.Shell.search == "af.shell.search")
        #expect(AppAccessibilityIDs.Shell.settings == "af.shell.settings")

        #expect(AppAccessibilityIDs.sanitizedComponent("  Claude 4.5 / Sonnet! ") == "claude-4-5-sonnet")
        #expect(AppAccessibilityIDs.sanitizedComponent("___") == "item")
        #expect(AppAccessibilityIDs.Shell.centerMainTab("Session #42") == "af.shell.centerMain.tab.session-42")

        #expect(AppShortcuts.newSessionKey == KeyEquivalent("n"))
        #expect(AppShortcuts.searchKey == KeyEquivalent("f"))
        #expect(AppShortcuts.settingsKey == KeyEquivalent(","))
        #expect(AppShortcuts.toggleBottomDockKey == KeyEquivalent("j"))

        #expect(DSKeyboardShortcutMapper.canonicalKey(forKeyCode: 45) == "n")
        #expect(DSKeyboardShortcutMapper.isEscapeKeyCode(53))
        let chord = KeyboardShortcutChord(key: "n", modifiers: [.shift, .command])
        #expect(chord.swiftUIKeyboardShortcut == KeyboardShortcut("n", modifiers: [.shift, .command]))

        AppWindowFocus.resignKeyWindowFirstResponder()

        final class ResponderSpy: NavigationSearchCommandHandling, BottomDockCommandHandling {
            var didFocus = false
            var didUnfocus = false
            var didToggleDock = false

            func focusSearch() {
                didFocus = true
            }

            func unfocusSearch() {
                didUnfocus = true
            }

            func toggleBottomInputMode() {
                didToggleDock = true
            }
        }

        let spy = ResponderSpy()
        let searchKeyPath: WritableKeyPath<FocusedValues, any NavigationSearchCommandHandling?> =
            \.navigationSearchHandler
        let dockKeyPath: WritableKeyPath<FocusedValues, any BottomDockCommandHandling?> = \.bottomDockHandler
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

    @Test
    func `All shortcut categories and commands resolve distinct EN and Cyrillic RU titles`() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        for category in AppShortcutCategory.allCases {
            let enTitle = AppStrings.Settings.shortcutCategoryTitle(category, manager: en)
            let ruTitle = AppStrings.Settings.shortcutCategoryTitle(category, manager: ru)
            #expect(!enTitle.isEmpty)
            #expect(!ruTitle.isEmpty)
            #expect(!enTitle.hasPrefix("settings.shortcuts."))
            #expect(!ruTitle.hasPrefix("settings.shortcuts."))
            #expect(enTitle != ruTitle)
            #expect(ruTitle.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }

        for command in AppShortcutCommandID.allCases {
            let enTitle = AppStrings.Settings.shortcutCommandTitle(command, manager: en)
            let ruTitle = AppStrings.Settings.shortcutCommandTitle(command, manager: ru)
            #expect(!enTitle.isEmpty)
            #expect(!ruTitle.isEmpty)
            #expect(!enTitle.hasPrefix("settings.shortcuts."))
            #expect(!ruTitle.hasPrefix("settings.shortcuts."))
            #expect(enTitle != ruTitle)
            #expect(ruTitle.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }

        let menuPairs: [(String, String)] = [
            (AppStrings.Settings.menuAgentTitle(manager: en), AppStrings.Settings.menuAgentTitle(manager: ru)),
            (AppStrings.Settings.menuViewTabsTitle(manager: en), AppStrings.Settings.menuViewTabsTitle(manager: ru)),
            (
                AppStrings.Settings.menuViewContextGraphTitle(manager: en),
                AppStrings.Settings.menuViewContextGraphTitle(manager: ru)
            ),
            (
                AppStrings.Settings.menuAgentCodeAndTerminalTitle(manager: en),
                AppStrings.Settings.menuAgentCodeAndTerminalTitle(manager: ru)
            )
        ]
        for (enTitle, ruTitle) in menuPairs {
            #expect(!enTitle.isEmpty)
            #expect(!ruTitle.isEmpty)
            #expect(!enTitle.hasPrefix("menu."))
            #expect(!ruTitle.hasPrefix("menu."))
            #expect(enTitle != ruTitle)
            #expect(ruTitle.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test
    func `App update strings expose localized EN and RU translations`() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        let updatePairs: [(String, String)] = [
            (AppStrings.Updates.menuCheckForUpdates(manager: en), AppStrings.Updates.menuCheckForUpdates(manager: ru)),
            (
                AppStrings.Updates.pillReady(version: "0.9.2-beta", manager: en),
                AppStrings.Updates.pillReady(version: "0.9.2-beta", manager: ru)
            ),
            (
                AppStrings.Updates.popoverRestartAction(manager: en),
                AppStrings.Updates.popoverRestartAction(manager: ru)
            ),
            (
                AppStrings.Updates.popoverChangelogAction(manager: en),
                AppStrings.Updates.popoverChangelogAction(manager: ru)
            ),
            (
                AppStrings.Updates.settingsSectionTitle(manager: en),
                AppStrings.Updates.settingsSectionTitle(manager: ru)
            ),
            (
                AppStrings.Updates.settingsCheckNowAction(manager: en),
                AppStrings.Updates.settingsCheckNowAction(manager: ru)
            )
        ]
        for (enTitle, ruTitle) in updatePairs {
            Self.assertLocalizedPair(en: enTitle, ru: ruTitle, forbiddenKeyPrefix: "updates.")
        }
    }

    private static func assertLocalizedPair(en: String, ru: String, forbiddenKeyPrefix: String) {
        #expect(!en.isEmpty)
        #expect(!ru.isEmpty)
        #expect(!en.hasPrefix(forbiddenKeyPrefix))
        #expect(!ru.hasPrefix(forbiddenKeyPrefix))
        #expect(en != ru)
        #expect(ru.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
    }
}

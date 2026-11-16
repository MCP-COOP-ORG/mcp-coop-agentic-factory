// ABOUTME: FeaturesTests/FeatureLocalizationAndAccessibilityTests.swift
// ROLE: Проверка EN/RU локализации и детерминированных accessibility-идентификаторов по всем 8 контурам фич.
// BOUNDARIES: Тестирует только DesignSystem-расширения AppStrings и AppAccessibilityIDs и отсутствие удалённых smoke-ключей.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, FeaturesTests)

import DesignSystem
import Domain
import Foundation
import Testing

@Suite("Feature Localization and Accessibility Tests")
@MainActor
struct FeatureLocalizationAndAccessibilityTests {
    private enum Tokens {
        static let cyrillicPattern = "[\\u0400-\\u04FF]"
        static let missingSentinel = "__AF_MISSING_KEY__"
    }

    @Test("All 8 feature AppStrings namespaces provide distinct non-empty EN and Cyrillic RU translations")
    func allFeatureLocalizationNamespacesHaveParity() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        let pairs: [(String, String)] = [
            (AppStrings.Projects.newProjectTooltip(manager: en), AppStrings.Projects.newProjectTooltip(manager: ru)),
            (AppStrings.Settings.modalTitle(manager: en), AppStrings.Settings.modalTitle(manager: ru)),
            (AppStrings.Orchestration.pipelineSectionTitle(manager: en), AppStrings.Orchestration.pipelineSectionTitle(manager: ru)),
            (AppStrings.Diagnostics.allTitle(manager: en), AppStrings.Diagnostics.allTitle(manager: ru)),
            (AppStrings.Chat.emptyPlaceholder(manager: en), AppStrings.Chat.emptyPlaceholder(manager: ru)),
            (AppStrings.PromptComposer.placeholder(manager: en), AppStrings.PromptComposer.placeholder(manager: ru)),
            (AppStrings.Terminal.promptModeTitle(manager: en), AppStrings.Terminal.promptModeTitle(manager: ru)),
            (AppStrings.SourceControl.changesTitle(manager: en), AppStrings.SourceControl.changesTitle(manager: ru))
        ]

        for (enText, ruText) in pairs {
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(ruText.range(of: Tokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test("All 8 feature AppAccessibilityIDs namespaces produce deterministic af.* identifiers")
    func allFeatureAccessibilityIDsAreDeterministic() {
        let sampleUUID = UUID(uuidString: "11111111-2222-3333-4444-555555555555") ?? UUID()
        let ids = [
            AppAccessibilityIDs.Projects.root,
            AppAccessibilityIDs.Settings.modal,
            AppAccessibilityIDs.Orchestration.deckRoot,
            AppAccessibilityIDs.Diagnostics.logsRoot,
            AppAccessibilityIDs.Chat.timeline,
            AppAccessibilityIDs.Chat.turn(sampleUUID),
            AppAccessibilityIDs.PromptComposer.textEditor,
            AppAccessibilityIDs.Terminal.container,
            AppAccessibilityIDs.SourceControl.changesRoot,
            AppAccessibilityIDs.Shell.workbenchRoot
        ]

        for identifier in ids {
            #expect(identifier.hasPrefix("af."))
        }
        #expect(Set(ids).count == ids.count)
    }

    @Test("Temporary smoke.*, ds.mode.*, and ds.modal.placeholder.* keys are absent from Localizable.xcstrings")
    func temporarySmokeAndPlaceholderKeysArePurged() {
        let en = LanguageManager(defaultLanguage: .english)
        let purgedKeys = [
            "smoke.title",
            "smoke.statusReady",
            "ds.mode.smoke",
            "ds.mode.showcase",
            "ds.modal.placeholder.settingsTitle",
            "ds.modal.placeholder.body"
        ]

        for key in purgedKeys {
            let resolved = en.localized(key, defaultValue: Tokens.missingSentinel)
            #expect(resolved == Tokens.missingSentinel)
        }
    }
}

// ABOUTME: DesignSystemTests/ActivityLogAndErrorLocalizationTests.swift
// ROLE: Юнит-тесты EN/RU локализации структурированных записей Activity Flow и нормализации ошибок в AppStrings.
// BOUNDARIES: Изолированные @MainActor тесты поверх DesignSystem и Domain без запуска приложения.
// CONTEXT: Тестовый таргет DesignSystemTests пакета AgenticFactoryKit.

@testable import DesignSystem
@testable import Domain
import Foundation
import Testing

@Suite("Activity Log & Error Normalization Localization")
struct ActivityLogAndErrorLocalizationTests {
    private struct StubDescribableError: DomainErrorDescribable {
        let userFacingCategory: UserFacingErrorCategory
        let technicalErrorDetail: String?
    }

    @Test("AppStrings.domainErrorMessage нормализует DomainErrorDescribable, URLError и CocoaError в EN и RU")
    func domainErrorNormalizationEnAndRu() {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let keychainError = StubDescribableError(
            userFacingCategory: .keychainAccessFailed,
            technicalErrorDetail: "SecItemCopyMatching: -25300"
        )
        let enKeychain = AppStrings.domainErrorMessage(keychainError, manager: enManager)
        let ruKeychain = AppStrings.domainErrorMessage(keychainError, manager: ruManager)
        #expect(!enKeychain.contains("-25300"))
        #expect(!ruKeychain.contains("-25300"))
        #expect(enKeychain != ruKeychain)

        let offlineError = URLError(.notConnectedToInternet)
        let enOffline = AppStrings.domainErrorMessage(offlineError, manager: enManager)
        let ruOffline = AppStrings.domainErrorMessage(offlineError, manager: ruManager)
        #expect(enOffline != ruOffline)

        let cancelled = CancellationError()
        let enCancelled = AppStrings.domainErrorMessage(cancelled, manager: enManager)
        let ruCancelled = AppStrings.domainErrorMessage(cancelled, manager: ruManager)
        #expect(enCancelled != ruCancelled)

        let detail = AppStrings.technicalErrorDetails(keychainError)
        #expect(detail == "SecItemCopyMatching: -25300")
    }

    @Test("AppStrings.activityLogTitle локализует RuntimeDiagnosticCode и использует fallback message для legacy-записей")
    func activityLogTitleLocalization() {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let structuredEntry = AgentLogEntry(
            level: .success,
            actorTag: .mainAgent,
            message: "Task completed",
            category: .turnCompleted,
            diagnosticCode: .turnCompleted(commandCount: 4, durationMilliseconds: 2_500)
        )
        let enTitle = AppStrings.activityLogTitle(for: structuredEntry, manager: enManager)
        let ruTitle = AppStrings.activityLogTitle(for: structuredEntry, manager: ruManager)
        #expect(enTitle.contains("4"))
        #expect(ruTitle.contains("4"))
        #expect(enTitle != ruTitle)

        let legacyEntry = AgentLogEntry(
            level: .info,
            actorTag: .mainAgent,
            message: "Plain legacy text"
        )
        #expect(AppStrings.activityLogTitle(for: legacyEntry, manager: ruManager) == "Plain legacy text")
    }

    @Test("AppStrings.formatActivityDuration форматирует миллисекунды и секунды")
    func activityDurationFormatting() {
        #expect(AppStrings.formatActivityDuration(milliseconds: 350) == "350ms")
        #expect(AppStrings.formatActivityDuration(milliseconds: 2_400) == "2.4s")
        #expect(AppStrings.formatActivityDuration(milliseconds: 18_300) == "18s")
    }
}

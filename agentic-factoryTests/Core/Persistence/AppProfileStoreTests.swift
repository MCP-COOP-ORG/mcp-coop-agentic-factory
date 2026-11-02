//
//  AppProfileStoreTests.swift
//  agentic-factoryTests
//  Core/Persistence
//  Модульные тесты хранилища профиля настроек приложения (AppProfileStore) и общий тестовый хелпер изоляции
//

import Testing
import Foundation
@testable import MCP_Coop_Agentic_Factory

@MainActor
extension AppProfileStore {
    private static let testSuitePrefix = "com.mcpcoop.agenticfactory.tests.profile"

    /// Выполняет тестовое замыкание с изолированным экземпляром `UserDefaults`, автоматически очищая его после завершения (DRY).
    static func withIsolatedTestStore(_ body: (_ defaults: UserDefaults, _ store: AppProfileStore) throws -> Void) rethrows {
        let suiteName = "\(testSuitePrefix).\(UUID().uuidString)"
        guard let isolatedDefaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Failed to create isolated UserDefaults suite")
            return
        }
        defer {
            isolatedDefaults.removePersistentDomain(forName: suiteName)
        }
        let store = AppProfileStore(userDefaults: isolatedDefaults)
        try body(isolatedDefaults, store)
    }

    /// Асинхронная перегрузка `withIsolatedTestStore` для интеграционных тестов рантайма и координатора (DRY).
    static func withIsolatedTestStore(_ body: (_ defaults: UserDefaults, _ store: AppProfileStore) async throws -> Void) async rethrows {
        let suiteName = "\(testSuitePrefix).\(UUID().uuidString)"
        guard let isolatedDefaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Failed to create isolated UserDefaults suite")
            return
        }
        defer {
            isolatedDefaults.removePersistentDomain(forName: suiteName)
        }
        let store = AppProfileStore(userDefaults: isolatedDefaults)
        try await body(isolatedDefaults, store)
    }
}

@Suite("AppProfileStore Tests")
@MainActor
struct AppProfileStoreTests {

    @Test("Defaults to system theme and system language, persists updates, and resets to defaults")
    func persistenceAndReset() {
        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            // Значения по умолчанию — системные
            #expect(store.themeType == .system)
            #expect(store.language == .system)

            // Сохраняем настройки в профиль
            store.themeType = .warmGraphite
            store.language = .russian

            // Повторная инициализация хранилища поверх того же UserDefaults восстанавливает сохранённый профиль
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.themeType == .warmGraphite)
            #expect(reloadedStore.language == .russian)

            // Сброс к значениям по умолчанию возвращает системные режимы
            reloadedStore.resetToDefaults()
            #expect(reloadedStore.themeType == .system)
            #expect(reloadedStore.language == .system)
            #expect(reloadedStore.trustedHookDigests.isEmpty)
        }
    }

    @Test("AC-9: Persists and normalizes trusted SHA-256 hook script digests")
    func trustedHookDigestsPersistenceAndNormalization() {
        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            let sampleDigestUpper = "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855"
            #expect(!store.isHookDigestTrusted(sampleDigestUpper))

            store.trustHookDigest(sampleDigestUpper)
            #expect(store.isHookDigestTrusted(sampleDigestUpper))
            #expect(store.isHookDigestTrusted(sampleDigestUpper.lowercased()))

            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.isHookDigestTrusted(sampleDigestUpper))
        }
    }

    @Test("AC-1 & AC-7: Persists lastActiveSessionID and autoCleanEmptyScratchSessions and resets to defaults")
    func sessionLifecyclePreferencesPersistenceAndReset() {
        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            #expect(store.lastActiveSessionID == nil)
            #expect(store.autoCleanEmptyScratchSessions == AppProfileStore.defaultAutoCleanEmptyScratchSessions)

            let savedSessionID = UUID()
            store.lastActiveSessionID = savedSessionID
            store.autoCleanEmptyScratchSessions = false

            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.lastActiveSessionID == savedSessionID)
            #expect(!reloadedStore.autoCleanEmptyScratchSessions)

            reloadedStore.resetToDefaults()
            #expect(reloadedStore.lastActiveSessionID == nil)
            #expect(reloadedStore.autoCleanEmptyScratchSessions == AppProfileStore.defaultAutoCleanEmptyScratchSessions)
        }
    }
}

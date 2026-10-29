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
    static func withIsolatedTestStore(_ body: (_ defaults: UserDefaults, _ store: AppProfileStore) -> Void) {
        let suiteName = "\(testSuitePrefix).\(UUID().uuidString)"
        guard let isolatedDefaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Failed to create isolated UserDefaults suite")
            return
        }
        defer {
            isolatedDefaults.removePersistentDomain(forName: suiteName)
        }
        let store = AppProfileStore(userDefaults: isolatedDefaults)
        body(isolatedDefaults, store)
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
        }
    }
}

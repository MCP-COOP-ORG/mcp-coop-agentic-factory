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
            #expect(store.engineeringMode == .graph)
            #expect(store.contextGraphMode == .enabled)
            #expect(store.apiRateLimitMode == .unlimited)

            // Сохраняем настройки в профиль
            store.themeType = .warmGraphite
            store.language = .russian
            store.engineeringMode = .loop
            store.contextGraphMode = .disabled
            store.apiRateLimitMode = .rateLimited

            // Повторная инициализация хранилища поверх того же UserDefaults восстанавливает сохранённый профиль
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.themeType == .warmGraphite)
            #expect(reloadedStore.language == .russian)
            #expect(reloadedStore.engineeringMode == .loop)
            #expect(reloadedStore.contextGraphMode == .disabled)
            #expect(reloadedStore.apiRateLimitMode == .rateLimited)

            // Сброс к значениям по умолчанию возвращает системные режимы
            reloadedStore.resetToDefaults()
            #expect(reloadedStore.themeType == .system)
            #expect(reloadedStore.language == .system)
            #expect(reloadedStore.engineeringMode == .graph)
            #expect(reloadedStore.contextGraphMode == .enabled)
            #expect(reloadedStore.apiRateLimitMode == .unlimited)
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

    @Test("AC-6: Persists externalIDE selection across store reloads and resets to nil")
    func externalIDEConfigurationPersistenceAndReset() {
        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            #expect(store.externalIDE == nil)

            let cursorSelection = ExternalIDESelection(knownIDE: .cursor)
            store.externalIDE = cursorSelection
            #expect(store.externalIDE == cursorSelection)
            #expect(store.externalIDE?.displayName == "Cursor")
            #expect(store.externalIDE?.bundleIdentifier == KnownExternalIDE.cursor.bundleIdentifier)
            #expect(store.externalIDE?.applicationPath == "/Applications/Cursor.app")

            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.externalIDE == cursorSelection)
            #expect(reloadedStore.externalIDE?.displayName == "Cursor")

            // Проверяем сброс externalIDE в nil при вызове resetToDefaults()
            reloadedStore.resetToDefaults()
            #expect(reloadedStore.externalIDE == nil)

            // Проверяем явное обнуление свойства externalIDE = nil
            reloadedStore.externalIDE = ExternalIDESelection(knownIDE: .zed)
            #expect(reloadedStore.externalIDE != nil)
            reloadedStore.externalIDE = nil
            #expect(reloadedStore.externalIDE == nil)
        }
    }

    @Test("AC-6: KnownExternalIDE metadata validation and test pickExternalIDEApplication override")
    func knownExternalIDEMetadataAndTestPickerOverride() {
        // Проверяем полноту и валидность каталога известных IDE
        #expect(KnownExternalIDE.allCases.count == 6)

        for known in KnownExternalIDE.allCases {
            #expect(!known.id.isEmpty)
            #expect(!known.bundleIdentifier.isEmpty)
            #expect(!known.displayName.isEmpty)
            #expect(!known.defaultApplicationPaths.isEmpty)
            #expect(known.defaultApplicationPaths.allSatisfy { $0.hasPrefix("/Applications/") })
        }

        #expect(KnownExternalIDE.xcode.displayName == "Xcode")
        #expect(KnownExternalIDE.cursor.displayName == "Cursor")
        #expect(KnownExternalIDE.vsCode.displayName == "VS Code")
        #expect(KnownExternalIDE.windsurf.displayName == "Windsurf")
        #expect(KnownExternalIDE.zed.displayName == "Zed")
        #expect(KnownExternalIDE.antigravity.displayName == "Antigravity")

        // Проверяем выбор пользовательского .app через MacOSWorkspaceSystemService при тестовом пути
        let customAppPath = "/Applications/CustomEditor.app"
        setenv(SandboxTokens.envKeyTestPickExternalIDEPath, customAppPath, 1)
        defer {
            unsetenv(SandboxTokens.envKeyTestPickExternalIDEPath)
        }

        let systemService = MacOSWorkspaceSystemService()
        let picked = systemService.pickExternalIDEApplication()
        #expect(picked != nil)
        #expect(picked?.applicationPath == customAppPath)
        #expect(picked?.displayName == "CustomEditor")
        #expect(picked?.id == customAppPath)
    }

    @Test("AC-9: Engineering mode defaults to .graph, persists .loop and .graph across store reloads, and resets to defaults")
    func engineeringModePersistenceResetAndTabItemWitness() {
        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            // 1. По умолчанию режим инжиниринга — .graph (Graph Engineering)
            #expect(store.engineeringMode == .graph)

            // 2. Сохраняем .loop
            store.engineeringMode = .loop
            #expect(store.engineeringMode == .loop)

            // 3. Перезагрузка поверх того же UserDefaults считывает .loop
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.engineeringMode == .loop)

            // 4. Сохраняем .graph и проверяем повторное считывание
            reloadedStore.engineeringMode = .graph
            let secondReloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(secondReloadedStore.engineeringMode == .graph)

            // 5. Переключаем на .loop и сбрасываем к настройкам по умолчанию -> возвращается .graph
            secondReloadedStore.engineeringMode = .loop
            secondReloadedStore.resetToDefaults()
            #expect(secondReloadedStore.engineeringMode == .graph)
        }

        // 6. Проверка конформности AgentEngineeringMode: AppSegmentedTabItem (AC-9)
        let loopItem: any AppSegmentedTabItem = AgentEngineeringMode.loop
        let graphItem: any AppSegmentedTabItem = AgentEngineeringMode.graph

        #expect(!loopItem.title.isEmpty)
        #expect(!graphItem.title.isEmpty)
        #expect(loopItem.title == AppStrings.settingsModelsEngineeringModeLoop)
        #expect(graphItem.title == AppStrings.settingsModelsEngineeringModeGraph)
        #expect(loopItem.systemImage == nil)
        #expect(graphItem.systemImage == nil)
        #expect(loopItem.accessibilityID == AppAccessibilityIDs.settingsModelsEngineeringModeSegment(id: AgentEngineeringMode.loop.rawValue))
        #expect(graphItem.accessibilityID == AppAccessibilityIDs.settingsModelsEngineeringModeSegment(id: AgentEngineeringMode.graph.rawValue))
    }

    private static let expectedContextGraphModeStorageKey = "app.profile.contextGraphMode"

    @Test("AC-11: Context graph mode defaults to .enabled, persists updates, resets to defaults, and conforms to AppSegmentedTabItem")
    func contextGraphModePersistenceResetAndTabItemWitness() {
        // 1. Проверка наличия ключа в StorageKey.allCases
        #expect(AppProfileStore.StorageKey.allCases.contains(.contextGraphMode))
        #expect(AppProfileStore.StorageKey.contextGraphMode.rawValue == Self.expectedContextGraphModeStorageKey)

        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            // 2. По умолчанию режим графа контекста — .enabled (isEnabled == true)
            #expect(store.contextGraphMode == .enabled)
            #expect(store.contextGraphMode.isEnabled)

            // 3. Сохраняем .disabled
            store.contextGraphMode = .disabled
            #expect(store.contextGraphMode == .disabled)
            #expect(!store.contextGraphMode.isEnabled)

            // 4. Перезагрузка поверх того же UserDefaults считывает .disabled
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.contextGraphMode == .disabled)
            #expect(!reloadedStore.contextGraphMode.isEnabled)

            // 5. Сохраняем .enabled и проверяем повторное считывание
            reloadedStore.contextGraphMode = .enabled
            let secondReloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(secondReloadedStore.contextGraphMode == .enabled)
            #expect(secondReloadedStore.contextGraphMode.isEnabled)

            // 6. Переключаем на .disabled и сбрасываем к настройкам по умолчанию -> возвращается .enabled
            secondReloadedStore.contextGraphMode = .disabled
            secondReloadedStore.resetToDefaults()
            #expect(secondReloadedStore.contextGraphMode == .enabled)
            #expect(secondReloadedStore.contextGraphMode.isEnabled)
        }

        // 7. Проверка конформности AgentContextGraphMode: AppSegmentedTabItem (AC-11)
        let enabledItem: any AppSegmentedTabItem = AgentContextGraphMode.enabled
        let disabledItem: any AppSegmentedTabItem = AgentContextGraphMode.disabled

        #expect(!enabledItem.title.isEmpty)
        #expect(!disabledItem.title.isEmpty)
        #expect(enabledItem.title == AppStrings.settingsModelsContextGraphModeEnabled)
        #expect(disabledItem.title == AppStrings.settingsModelsContextGraphModeDisabled)
        #expect(enabledItem.systemImage == nil)
        #expect(disabledItem.systemImage == nil)
        #expect(enabledItem.accessibilityID == AppAccessibilityIDs.settingsModelsContextGraphModeSegment(id: AgentContextGraphMode.enabled.rawValue))
        #expect(disabledItem.accessibilityID == AppAccessibilityIDs.settingsModelsContextGraphModeSegment(id: AgentContextGraphMode.disabled.rawValue))
        #expect(enabledItem.accessibilityID == "\(AppAccessibilityIDs.settingsModelsContextGraphModeSegmentPrefix)\(AgentContextGraphMode.enabled.rawValue)")
        #expect(disabledItem.accessibilityID == "\(AppAccessibilityIDs.settingsModelsContextGraphModeSegmentPrefix)\(AgentContextGraphMode.disabled.rawValue)")
    }

    private static let expectedAPIRateLimitModeStorageKey = "app.profile.apiRateLimitMode"

    @Test("AC-13: API rate-limit mode defaults to .unlimited, persists updates, resets to defaults, and conforms to AppSegmentedTabItem")
    func apiRateLimitModePersistenceResetAndTabItemWitness() {
        // 1. Проверка наличия ключа в StorageKey.allCases
        #expect(AppProfileStore.StorageKey.allCases.contains(.apiRateLimitMode))
        #expect(AppProfileStore.StorageKey.apiRateLimitMode.rawValue == Self.expectedAPIRateLimitModeStorageKey)

        AppProfileStore.withIsolatedTestStore { isolatedDefaults, store in
            // 2. По умолчанию режим лимитов API — .unlimited (isRateLimited == false)
            #expect(store.apiRateLimitMode == .unlimited)
            #expect(!store.apiRateLimitMode.isRateLimited)

            // 3. Сохраняем .rateLimited
            store.apiRateLimitMode = .rateLimited
            #expect(store.apiRateLimitMode == .rateLimited)
            #expect(store.apiRateLimitMode.isRateLimited)

            // 4. Перезагрузка поверх того же UserDefaults считывает .rateLimited
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.apiRateLimitMode == .rateLimited)
            #expect(reloadedStore.apiRateLimitMode.isRateLimited)

            // 5. Сохраняем .unlimited и проверяем повторное считывание
            reloadedStore.apiRateLimitMode = .unlimited
            let secondReloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(secondReloadedStore.apiRateLimitMode == .unlimited)
            #expect(!secondReloadedStore.apiRateLimitMode.isRateLimited)

            // 6. Переключаем на .rateLimited и сбрасываем к настройкам по умолчанию -> возвращается .unlimited
            secondReloadedStore.apiRateLimitMode = .rateLimited
            secondReloadedStore.resetToDefaults()
            #expect(secondReloadedStore.apiRateLimitMode == .unlimited)
            #expect(!secondReloadedStore.apiRateLimitMode.isRateLimited)
        }

        // 7. Проверка конформности AgentAPIRateLimitMode: AppSegmentedTabItem (AC-13)
        let unlimitedItem: any AppSegmentedTabItem = AgentAPIRateLimitMode.unlimited
        let rateLimitedItem: any AppSegmentedTabItem = AgentAPIRateLimitMode.rateLimited

        #expect(!unlimitedItem.title.isEmpty)
        #expect(!rateLimitedItem.title.isEmpty)
        #expect(unlimitedItem.title == AppStrings.settingsModelsRateLimitModeUnlimited)
        #expect(rateLimitedItem.title == AppStrings.settingsModelsRateLimitModeLimited)
        #expect(unlimitedItem.systemImage == nil)
        #expect(rateLimitedItem.systemImage == nil)
        #expect(unlimitedItem.accessibilityID == AppAccessibilityIDs.settingsModelsRateLimitModeSegment(id: AgentAPIRateLimitMode.unlimited.rawValue))
        #expect(rateLimitedItem.accessibilityID == AppAccessibilityIDs.settingsModelsRateLimitModeSegment(id: AgentAPIRateLimitMode.rateLimited.rawValue))
    }
}

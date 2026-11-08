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

            // Сохраняем настройки в профиль
            store.themeType = .warmGraphite
            store.language = .russian
            store.engineeringMode = .loop

            // Повторная инициализация хранилища поверх того же UserDefaults восстанавливает сохранённый профиль
            let reloadedStore = AppProfileStore(userDefaults: isolatedDefaults)
            #expect(reloadedStore.themeType == .warmGraphite)
            #expect(reloadedStore.language == .russian)
            #expect(reloadedStore.engineeringMode == .loop)

            // Сброс к значениям по умолчанию возвращает системные режимы
            reloadedStore.resetToDefaults()
            #expect(reloadedStore.themeType == .system)
            #expect(reloadedStore.language == .system)
            #expect(reloadedStore.engineeringMode == .graph)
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
        #expect(loopItem.accessibilityID == "\(AppAccessibilityIDs.settingsModelsEngineeringModePicker).loop")
        #expect(graphItem.accessibilityID == "\(AppAccessibilityIDs.settingsModelsEngineeringModePicker).graph")
    }
}

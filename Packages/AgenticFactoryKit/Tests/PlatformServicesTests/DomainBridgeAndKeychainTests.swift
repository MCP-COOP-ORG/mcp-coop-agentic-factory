// ABOUTME: PlatformServicesTests/DomainBridgeAndKeychainTests.swift
// ROLE: Модульные тесты мостовой дельты Domain (AppThemeMode, AppLanguageCode, RuntimeDiagnosticCode, AppProfileStoring) и MacOSKeychainService.
// BOUNDARIES: Запрещены обращения к реальным пользовательским ключам в системном Keychain и модальные диалоги macOS.
// CONTEXT: Тестовый сьют PlatformServicesTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import Foundation
import PlatformServices
import Security
import Testing

@Suite("Domain Bridge Delta & Keychain Isolation Tests", .serialized)
struct DomainBridgeAndKeychainTests {
    private enum TestTokens {
        static let legacyDarkRaw = "warmGraphite"
        static let canonicalDarkRaw = "dark"
        static let invalidThemeJSON = "\"neonCyberpunk\""
        static let ephemeralLLMService = "com.mcp-coop.tests.ephemeral.vault"
        static let sampleAPIKey = "sk-test-secret-12345"
        static let updatedAPIKey = "sk-test-updated-67890"
        static let sampleServerID = "github-mcp"
        static let sampleEnvKey = "GITHUB_PERSONAL_ACCESS_TOKEN"
        static let sampleEnvSecret = "ghp_ephemeral_token_999"
        static let sampleTrustedDigest = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        static let untrustedDigest = "0000000000000000000000000000000000000000000000000000000000000000"
    }

    private final class MockProfileStore: AppProfileStoring, Sendable {
        private struct State {
            var themeMode: AppThemeMode = .system
            var languageCode: AppLanguageCode = .system
            var trustedDigests: Set<String> = []
            var lastSessionID: UUID?
            var autoClean: Bool = true
        }

        private let state = MutexBox(State())

        var themeMode: AppThemeMode {
            get { state.withLock { $0.themeMode } }
            set { state.withLock { $0.themeMode = newValue } }
        }

        var languageCode: AppLanguageCode {
            get { state.withLock { $0.languageCode } }
            set { state.withLock { $0.languageCode = newValue } }
        }

        var lastActiveSessionID: UUID? {
            get { state.withLock { $0.lastSessionID } }
            set { state.withLock { $0.lastSessionID = newValue } }
        }

        var autoCleanEmptyScratchSessions: Bool {
            get { state.withLock { $0.autoClean } }
            set { state.withLock { $0.autoClean = newValue } }
        }

        func isHookDigestTrusted(_ sha256Hex: String) -> Bool {
            state.withLock { $0.trustedDigests.contains(sha256Hex) }
        }

        func trustHookDigest(_ sha256Hex: String) {
            state.withLock { _ = $0.trustedDigests.insert(sha256Hex) }
        }
    }

    @Test
    func `AppThemeMode и AppLanguageCode сохраняют 100% совместимость rawValue с профилем UserDefaults`() throws {
        #expect(AppThemeMode.system.rawValue == "system")
        #expect(AppThemeMode.light.rawValue == "light")
        #expect(AppThemeMode.dark.rawValue == TestTokens.legacyDarkRaw)
        #expect(AppThemeMode.warmGraphite == .dark)
        #expect(AppThemeMode.pickerOrder == [.system, .light, .dark])

        let encodedDark = try JSONEncoder().encode(AppThemeMode.dark)
        let encodedString = try #require(String(data: encodedDark, encoding: .utf8))
        #expect(encodedString == "\"\(TestTokens.legacyDarkRaw)\"")
        #expect(try JSONDecoder().decode(AppThemeMode.self, from: encodedDark) == .dark)

        let canonicalAliasData = Data("\"\(TestTokens.canonicalDarkRaw)\"".utf8)
        #expect(try JSONDecoder().decode(AppThemeMode.self, from: canonicalAliasData) == .dark)

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(AppThemeMode.self, from: Data(TestTokens.invalidThemeJSON.utf8))
        }

        #expect(AppLanguageCode.system.rawValue == "system")
        #expect(AppLanguageCode.system.localeIdentifier == nil)
        #expect(AppLanguageCode.english.rawValue == "en")
        #expect(AppLanguageCode.english.localeIdentifier == "en")
        #expect(AppLanguageCode.russian.rawValue == "ru")
        #expect(AppLanguageCode.russian.localeIdentifier == "ru")
    }

    @Test
    func `RuntimeDiagnosticCode генерирует детерминированные английские сообщения и сериализуется в Codable`() throws {
        let samples: [RuntimeDiagnosticCode] = [
            .llmNoModelConfigured,
            .llmRateLimitChainRotated(throttledModel: "Gemini Pro", readyModel: "Claude Sonnet"),
            .llmRateLimitPacingWait(modelTitle: "Gemini Flash", seconds: 4),
            .llmRequestStarted(modelTitle: "Claude Sonnet", provider: "Anthropic", modelID: "claude-sonnet-4-5"),
            .llmRequestSucceeded(modelTitle: "Claude Sonnet"),
            .llmRequestFailed(modelTitle: "Claude Sonnet", reason: "HTTP 503"),
            .llmRateLimitCooldownRetry(modelTitle: "Gemini Pro", waitSeconds: 12, attempt: 1, maxAttempts: 3),
            .llmDailyQuotaExhausted(modelTitle: "Gemini Pro", limit: 250),
            .llmFallbackTriggered(failedModel: "Gemini Pro", nextModel: "Claude Sonnet", reason: "429"),
            .externalHookBlockedDigest,
            .sessionStartScratchVerified,
            .sessionStartProjectVerified,
            .worktreeIsolationActivated(path: "/tmp/worktree-1"),
            .directCheckoutRestored(path: "/tmp/project"),
            .offlinePromptAcknowledged,
            .defaultUntitledSessionTitle,
            .gitPushSucceeded(branch: "main"),
            .gitPushFailed(reason: "remote rejected"),
            .changesFileReverted(relativePath: "Sources/App.swift"),
            .changesAllFilesReverted(count: 3)
        ]

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for code in samples {
            let message = code.defaultTechnicalMessage
            #expect(!message.isEmpty)
            let data = try encoder.encode(code)
            let decoded = try decoder.decode(RuntimeDiagnosticCode.self, from: data)
            #expect(decoded == code)
            #expect(decoded.defaultTechnicalMessage == message)
        }

        #expect(RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage == "New Conversation")
        #expect(
            RuntimeDiagnosticCode.llmRateLimitCooldownRetry(
                modelTitle: "Jev",
                waitSeconds: 5,
                attempt: 2,
                maxAttempts: 4
            ).defaultTechnicalMessage.contains("(retry 2/4)")
        )
    }

    @Test
    func `AppProfileStoring позволяет проверять доверие SHA-256 дайджестов из фоновой задачи без прыжка на MainActor`(
    ) async {
        let store = MockProfileStore()
        store.trustHookDigest(TestTokens.sampleTrustedDigest)
        store.themeType = .dark
        store.language = .russian

        #expect(store.themeMode == .dark)
        #expect(store.languageCode == .russian)
        #expect(store.engineeringMode == .graph)
        #expect(store.contextGraphMode == .enabled)
        #expect(store.apiRateLimitMode == .unlimited)
        #expect(store.sandboxRoutingPolicy == .autoHybrid)

        let trustedResult = await Task.detached {
            store.isHookDigestTrusted(TestTokens.sampleTrustedDigest)
                && !store.isHookDigestTrusted(TestTokens.untrustedDigest)
        }.value
        #expect(trustedResult)
    }

    @Test
    func `InMemoryKeychainStore изолированно хранит и очищает ключи LLM и секреты MCP`() throws {
        let store = InMemoryKeychainStore()
        let modelID = UUID()

        try store.saveAPIKey(TestTokens.sampleAPIKey, forModelID: modelID)
        #expect(try store.loadAPIKey(forModelID: modelID) == TestTokens.sampleAPIKey)

        try store.saveServerSecret(
            TestTokens.sampleEnvSecret,
            serverID: TestTokens.sampleServerID,
            keyName: TestTokens.sampleEnvKey
        )
        let resolvedSecrets = store.loadConfiguredSecrets(
            for: TestTokens.sampleServerID,
            keyNames: [TestTokens.sampleEnvKey, "MISSING_KEY"]
        )
        #expect(resolvedSecrets == [TestTokens.sampleEnvKey: TestTokens.sampleEnvSecret])

        try store.deleteAPIKey(forModelID: modelID)
        #expect(try store.loadAPIKey(forModelID: modelID) == nil)

        store.reset()
        #expect(try store
            .loadServerSecret(serverID: TestTokens.sampleServerID, keyName: TestTokens.sampleEnvKey) == nil)
    }

    @Test
    func `MacOSKeychainService хранит все секреты в едином JSON-сейфе с RAM-кэшем и обработкой ошибок OSStatus`(
    ) throws {
        MacOSKeychainService.clearRuntimeCache()
        defer { MacOSKeychainService.clearRuntimeCache() }

        let backingDict = MutexBox<[String: Data]>([:])
        let copyCalls = MutexBox<Int>(0)
        let mockBackend = makeMockKeychainBackend(backingDict: backingDict, copyCalls: copyCalls)

        let service = MacOSKeychainService(
            serviceName: "\(TestTokens.ephemeralLLMService).\(UUID().uuidString)",
            useInMemoryWhenProfileOverridden: false,
            backend: mockBackend
        )

        let firstModelID = UUID()
        let secondModelID = UUID()

        // 1. Пустой сейф: 0 чтений тела секрета
        #expect(try service.loadAPIKey(forModelID: firstModelID) == nil)
        #expect(copyCalls.withLock { $0 } == 0)

        // 2. Несколько ключей моделей и MCP-секрет ложатся в ровно 1 запись Keychain
        try service.saveAPIKey(TestTokens.sampleAPIKey, forModelID: firstModelID)
        try service.saveAPIKey(TestTokens.updatedAPIKey, forModelID: secondModelID)
        try service.saveServerSecret(
            TestTokens.sampleEnvSecret,
            serverID: TestTokens.sampleServerID,
            keyName: TestTokens.sampleEnvKey
        )
        #expect(backingDict.withLock { $0.count } == 1)

        // 3. Холодный перезапуск загружает все ключи моделей и MCP за ровно 1 чтение сейфа
        MacOSKeychainService.clearRuntimeCache()
        #expect(try service.loadAPIKey(forModelID: firstModelID) == TestTokens.sampleAPIKey)
        #expect(try service.loadAPIKey(forModelID: secondModelID) == TestTokens.updatedAPIKey)
        #expect(
            try service.loadServerSecret(
                serverID: TestTokens.sampleServerID,
                keyName: TestTokens.sampleEnvKey
            ) == TestTokens.sampleEnvSecret
        )
        #expect(copyCalls.withLock { $0 } == 1)

        // 4. Полное удаление секретов удаляет запись сейфа из Keychain
        try service.deleteAPIKey(forModelID: firstModelID)
        try service.deleteAPIKey(forModelID: secondModelID)
        try service.deleteServerSecret(serverID: TestTokens.sampleServerID, keyName: TestTokens.sampleEnvKey)
        #expect(backingDict.withLock { $0.isEmpty })

        // 5. Некорректный JSON и ошибки OSStatus обрабатываются детерминированно
        let invalidPayloadBackend = KeychainSecItemBackend(
            exists: { _ in errSecSuccess },
            update: { _, _ in errSecAuthFailed },
            add: { _, _ in errSecAuthFailed },
            copyMatching: { _ in (errSecSuccess, Data([0xFF, 0xFE])) },
            delete: { _ in errSecAuthFailed }
        )
        let failingService = MacOSKeychainService(
            serviceName: "\(TestTokens.ephemeralLLMService).fail",
            useInMemoryWhenProfileOverridden: false,
            backend: invalidPayloadBackend
        )

        #expect(throws: KeychainError.unexpectedDataFormat) {
            _ = try failingService.loadAPIKey(forModelID: UUID())
        }
        #expect(throws: KeychainError.self) {
            try failingService.saveAPIKey(TestTokens.sampleAPIKey, forModelID: UUID())
        }
    }

    @Test
    func `KeychainSecItemBackend migrates from legacy and deletes both stores without resurrection`() throws {
        let dpStore = MutexBox<[String: Data]>([:])
        let legacyStore = MutexBox<[String: Data]>([:])
        let backend = makeDataProtectionMockBackend(
            dpStore: dpStore,
            legacyStore: legacyStore,
            dpAvailable: true
        )
        let serviceName = "\(TestTokens.ephemeralLLMService).dp.\(UUID().uuidString)"
        let service = MacOSKeychainService(
            serviceName: serviceName,
            useInMemoryWhenProfileOverridden: false,
            backend: backend
        )
        let modelID = UUID()
        // Записываем ключ напрямую в legacy-хранилище через fallback-драйвер.
        let legacyOnlyBackend = makeDataProtectionMockBackend(
            dpStore: dpStore,
            legacyStore: legacyStore,
            dpAvailable: false
        )
        let legacyWriter = MacOSKeychainService(
            serviceName: serviceName,
            useInMemoryWhenProfileOverridden: false,
            backend: legacyOnlyBackend
        )
        try legacyWriter.saveAPIKey(TestTokens.sampleAPIKey, forModelID: modelID)
        #expect(dpStore.withLock { $0.isEmpty })
        #expect(legacyStore.withLock { $0.count } == 1)

        // Холодный старт с DP мигрирует сейф из legacy в DP.
        MacOSKeychainService.clearRuntimeCache()
        #expect(try service.loadAPIKey(forModelID: modelID) == TestTokens.sampleAPIKey)
        #expect(dpStore.withLock { $0.count } == 1)

        // Удаление последнего ключа очищает и DP, и legacy — после рестарта ключ не воскресает.
        try service.deleteAPIKey(forModelID: modelID)
        #expect(dpStore.withLock { $0.isEmpty })
        #expect(legacyStore.withLock { $0.isEmpty })

        MacOSKeychainService.clearRuntimeCache()
        #expect(try service.loadAPIKey(forModelID: modelID) == nil)
    }

    private func makeDataProtectionMockBackend(
        dpStore: MutexBox<[String: Data]>,
        legacyStore: MutexBox<[String: Data]>,
        dpAvailable: Bool
    ) -> KeychainSecItemBackend {
        @Sendable func key(for query: [String: String]) -> String {
            "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
        }
        return KeychainSecItemBackend.makeDataProtectionAware(
            driver: KeychainSecItemDriver(
                exists: { query, isDP, _ in
                    if isDP, !dpAvailable {
                        return errSecMissingEntitlement
                    }
                    let store = isDP ? dpStore : legacyStore
                    return store.withLock { $0[key(for: query)] != nil ? errSecSuccess : errSecItemNotFound }
                },
                update: { query, data, isDP in
                    if isDP, !dpAvailable {
                        return errSecMissingEntitlement
                    }
                    let store = isDP ? dpStore : legacyStore
                    return store.withLock { dict in
                        guard dict[key(for: query)] != nil else { return errSecItemNotFound }
                        dict[key(for: query)] = data
                        return errSecSuccess
                    }
                },
                add: { query, data, isDP in
                    if isDP, !dpAvailable {
                        return errSecMissingEntitlement
                    }
                    let store = isDP ? dpStore : legacyStore
                    store.withLock { $0[key(for: query)] = data }
                    return errSecSuccess
                },
                copyMatching: { query, isDP, _ in
                    if isDP, !dpAvailable {
                        return (errSecMissingEntitlement, nil)
                    }
                    let store = isDP ? dpStore : legacyStore
                    return store.withLock { dict in
                        guard let value = dict[key(for: query)] else { return (errSecItemNotFound, nil) }
                        return (errSecSuccess, value)
                    }
                },
                delete: { query, isDP in
                    if isDP, !dpAvailable {
                        return errSecMissingEntitlement
                    }
                    let store = isDP ? dpStore : legacyStore
                    return store.withLock { dict in
                        guard dict.removeValue(forKey: key(for: query)) != nil else { return errSecItemNotFound }
                        return errSecSuccess
                    }
                }
            )
        )
    }

    private func makeMockKeychainBackend(
        backingDict: MutexBox<[String: Data]>,
        copyCalls: MutexBox<Int>
    ) -> KeychainSecItemBackend {
        KeychainSecItemBackend(
            exists: { query in
                let key = "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
                return backingDict.withLock { $0[key] != nil ? errSecSuccess : errSecItemNotFound }
            },
            update: { query, data in
                let key = "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
                return backingDict.withLock { dict in
                    guard dict[key] != nil else { return errSecItemNotFound }
                    dict[key] = data
                    return errSecSuccess
                }
            },
            add: { query, data in
                let key = "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
                backingDict.withLock { $0[key] = data }
                return errSecSuccess
            },
            copyMatching: { query in
                copyCalls.withLock { $0 += 1 }
                let key = "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
                return backingDict.withLock { dict in
                    guard let value = dict[key] else { return (errSecItemNotFound, nil) }
                    return (errSecSuccess, value)
                }
            },
            delete: { query in
                let key = "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
                return backingDict.withLock { dict in
                    guard dict.removeValue(forKey: key) != nil else { return errSecItemNotFound }
                    return errSecSuccess
                }
            }
        )
    }
}

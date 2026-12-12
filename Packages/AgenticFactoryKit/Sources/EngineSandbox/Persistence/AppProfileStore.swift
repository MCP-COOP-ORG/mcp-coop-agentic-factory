// ABOUTME: EngineSandbox/Persistence/AppProfileStore.swift
// ROLE: Потокобезопасное Sendable-хранилище пользовательского профиля поверх UserDefaults и MutexBox без привязки к @MainActor.
// BOUNDARIES: nonisolated; запрещены импорты SwiftUI/AppKit, обращение к AppStrings и изоляция @MainActor.
// CONTEXT: Реализует доменный контракт AppProfileStoring для настроек темы, языка и режимов агентов в AppComposition и EngineRuntime.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасное хранилище настроек профиля приложения поверх `UserDefaults` и `MutexBox`.
package final class AppProfileStore: AppProfileStoring {
    package static let shared = AppProfileStore()
    package static let defaultAutoCleanEmptyScratchSessions = true
    package static let defaultAutoCaptureEvalCases = true

    /// Типизированные ключи профиля настроек с сохранением обратной совместимости схемы `UserDefaults`.
    enum StorageKey: String, CaseIterable, Sendable {
        case themeType = "app.profile.themeType"
        case lightThemeVariant = "app.profile.lightThemeVariant"
        case darkThemeVariant = "app.profile.darkThemeVariant"
        case language = "app.profile.language"
        case engineeringMode = "app.profile.engineeringMode"
        case contextGraphMode = "app.profile.contextGraphMode"
        case apiRateLimitMode = "app.profile.apiRateLimitMode"
        case sandboxRoutingPolicy = "app.profile.sandboxRoutingPolicy"
        case sandboxResourceQuota = "app.profile.sandboxResourceQuota"
        case projectSecurityPolicy = "app.profile.projectSecurityPolicy"
        case trustedHookDigests = "app.profile.trustedHookDigests"
        case lastActiveSessionID = "app.profile.lastActiveSessionID"
        case autoCleanEmptyScratchSessions = "app.profile.autoCleanEmptyScratchSessions"
        case autoCaptureEvalCases = "app.profile.autoCaptureEvalCases"
        case externalIDE = "app.profile.externalIDE"
        case keyboardShortcuts = "app.profile.keyboardShortcuts"
    }

    /// Доказательство безопасности: системный класс Foundation.UserDefaults потокобезопасен на уровне ОС,
    /// а все составные операции чтения-модификации-записи дополнительно сериализуются через `lock` (MutexBox).
    private struct SendableDefaultsHandle: @unchecked Sendable {
        let defaults: UserDefaults
    }

    private let handle: SendableDefaultsHandle
    private let lock = MutexBox<Void>(())

    package init(userDefaults: UserDefaults = .standard) {
        self.handle = SendableDefaultsHandle(defaults: userDefaults)
    }

    package var themeMode: AppThemeMode {
        get {
            lock.withLock { _ in
                guard let raw = handle.defaults.string(forKey: StorageKey.themeType.rawValue) else {
                    return .system
                }
                if let exact = AppThemeMode(rawValue: raw) {
                    return exact
                }
                if raw == "dark" {
                    return .dark
                }
                return .system
            }
        }
        set {
            lock.withLock { _ in
                handle.defaults.set(newValue.rawValue, forKey: StorageKey.themeType.rawValue)
            }
        }
    }

    package var lightThemeVariant: AppLightThemeVariant {
        get { readRawRepresentable(forKey: .lightThemeVariant, default: .defaultValue) }
        set { writeRawRepresentable(newValue, forKey: .lightThemeVariant) }
    }

    package var darkThemeVariant: AppDarkThemeVariant {
        get { readRawRepresentable(forKey: .darkThemeVariant, default: .defaultValue) }
        set { writeRawRepresentable(newValue, forKey: .darkThemeVariant) }
    }

    package var languageCode: AppLanguageCode {
        get { readRawRepresentable(forKey: .language, default: .system) }
        set { writeRawRepresentable(newValue, forKey: .language) }
    }

    package var engineeringMode: AgentEngineeringMode {
        get { readRawRepresentable(forKey: .engineeringMode, default: .graph) }
        set { writeRawRepresentable(newValue, forKey: .engineeringMode) }
    }

    package var contextGraphMode: AgentContextGraphMode {
        get { readRawRepresentable(forKey: .contextGraphMode, default: .enabled) }
        set { writeRawRepresentable(newValue, forKey: .contextGraphMode) }
    }

    package var apiRateLimitMode: AgentAPIRateLimitMode {
        get { readRawRepresentable(forKey: .apiRateLimitMode, default: .unlimited) }
        set { writeRawRepresentable(newValue, forKey: .apiRateLimitMode) }
    }

    package var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { readRawRepresentable(forKey: .sandboxRoutingPolicy, default: .autoHybrid) }
        set { writeRawRepresentable(newValue, forKey: .sandboxRoutingPolicy) }
    }

    package var sandboxResourceQuota: SandboxResourceQuota {
        get { readCodable(forKey: .sandboxResourceQuota, default: SandboxResourceQuota.defaultValue).clamped() }
        set { writeCodable(newValue.clamped(), forKey: .sandboxResourceQuota) }
    }

    package var projectSecurityPolicy: ProjectSecurityPolicy {
        get { readCodable(forKey: .projectSecurityPolicy, default: ProjectSecurityPolicy.defaultValue) }
        set { writeCodable(newValue, forKey: .projectSecurityPolicy) }
    }

    package var keyboardShortcuts: KeyboardShortcutConfiguration {
        get { readCodable(forKey: .keyboardShortcuts, default: .defaultValue) }
        set { writeCodable(newValue, forKey: .keyboardShortcuts) }
    }

    package var trustedHookDigests: Set<String> {
        get {
            lock.withLock { _ in
                let stored = handle.defaults.stringArray(forKey: StorageKey.trustedHookDigests.rawValue) ?? []
                return Set(stored.map { $0.lowercased() })
            }
        }
        set {
            lock.withLock { _ in
                let normalized = newValue.map { $0.lowercased() }.sorted()
                handle.defaults.set(normalized, forKey: StorageKey.trustedHookDigests.rawValue)
            }
        }
    }

    package func isHookDigestTrusted(_ sha256Hex: String) -> Bool {
        let normalized = sha256Hex.lowercased()
        return trustedHookDigests.contains(normalized)
    }

    package func trustHookDigest(_ sha256Hex: String) {
        let normalized = sha256Hex.lowercased()
        lock.withLock { _ in
            let stored = handle.defaults.stringArray(forKey: StorageKey.trustedHookDigests.rawValue) ?? []
            var set = Set(stored.map { $0.lowercased() })
            set.insert(normalized)
            handle.defaults.set(set.sorted(), forKey: StorageKey.trustedHookDigests.rawValue)
        }
    }

    package var lastActiveSessionID: UUID? {
        get {
            lock.withLock { _ in
                guard let raw = handle.defaults.string(forKey: StorageKey.lastActiveSessionID.rawValue) else {
                    return nil
                }
                return UUID(uuidString: raw)
            }
        }
        set {
            lock.withLock { _ in
                if let newValue {
                    handle.defaults.set(newValue.uuidString, forKey: StorageKey.lastActiveSessionID.rawValue)
                } else {
                    handle.defaults.removeObject(forKey: StorageKey.lastActiveSessionID.rawValue)
                }
            }
        }
    }

    package var autoCleanEmptyScratchSessions: Bool {
        get {
            lock.withLock { _ in
                guard handle.defaults.object(forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue) != nil else {
                    return Self.defaultAutoCleanEmptyScratchSessions
                }
                return handle.defaults.bool(forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue)
            }
        }
        set {
            lock.withLock { _ in
                handle.defaults.set(newValue, forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue)
            }
        }
    }

    package var autoCaptureEvalCases: Bool {
        get {
            lock.withLock { _ in
                guard handle.defaults.object(forKey: StorageKey.autoCaptureEvalCases.rawValue) != nil else {
                    return Self.defaultAutoCaptureEvalCases
                }
                return handle.defaults.bool(forKey: StorageKey.autoCaptureEvalCases.rawValue)
            }
        }
        set {
            lock.withLock { _ in
                handle.defaults.set(newValue, forKey: StorageKey.autoCaptureEvalCases.rawValue)
            }
        }
    }

    package var externalIDE: ExternalIDESelection? {
        get {
            lock.withLock { _ in
                guard let data = handle.defaults.data(forKey: StorageKey.externalIDE.rawValue) else {
                    return nil
                }
                return try? JSONDecoder().decode(ExternalIDESelection.self, from: data)
            }
        }
        set {
            lock.withLock { _ in
                if let newValue {
                    if let encoded = try? JSONEncoder().encode(newValue) {
                        handle.defaults.set(encoded, forKey: StorageKey.externalIDE.rawValue)
                    }
                } else {
                    handle.defaults.removeObject(forKey: StorageKey.externalIDE.rawValue)
                }
            }
        }
    }

    package func resetToDefaults() {
        lock.withLock { _ in
            for key in StorageKey.allCases {
                handle.defaults.removeObject(forKey: key.rawValue)
            }
        }
    }

    private func readCodable<T: Decodable & Sendable>(forKey key: StorageKey, default defaultValue: T) -> T {
        lock.withLock { _ in
            guard let data = handle.defaults.data(forKey: key.rawValue),
                  let decoded = try? JSONDecoder().decode(T.self, from: data) else {
                return defaultValue
            }
            return decoded
        }
    }

    private func writeCodable(_ value: some Encodable & Sendable, forKey key: StorageKey) {
        lock.withLock { _ in
            if let encoded = try? JSONEncoder().encode(value) {
                handle.defaults.set(encoded, forKey: key.rawValue)
            }
        }
    }

    // MARK: - Приватные обобщённые аксессоры

    private func readRawRepresentable<T: RawRepresentable & Sendable>(
        forKey key: StorageKey,
        default defaultValue: T
    ) -> T where T.RawValue == String {
        lock.withLock { _ in
            guard let raw = handle.defaults.string(forKey: key.rawValue),
                  let resolved = T(rawValue: raw) else {
                return defaultValue
            }
            return resolved
        }
    }

    private func writeRawRepresentable<T: RawRepresentable>(
        _ newValue: T,
        forKey key: StorageKey
    ) where T.RawValue == String {
        lock.withLock { _ in
            handle.defaults.set(newValue.rawValue, forKey: key.rawValue)
        }
    }
}

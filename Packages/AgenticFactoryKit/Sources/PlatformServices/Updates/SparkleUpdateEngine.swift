// ABOUTME: PlatformServices/Updates/SparkleUpdateEngine.swift
// ROLE: Инкапсулированный движок автообновлений Sparkle 2 с фоновыми проверками, каналами Beta/Stable и AsyncStream статусов.
// BOUNDARIES: Единственный фасад Sparkle в пакете; запрещена утечка SPUUpdater/SPUUserDriver наружу PlatformServices.
// CONTEXT: Запускается из AppComposition после Frame 0 и транслирует обновления статуса в SettingsStore.

package import Domain
package import Foundation
internal import Sparkle

private enum SparklePreferencesKeys {
    static let channelKey = "mcp.coop.updates.channel"
    static let autoCheckKey = "mcp.coop.updates.autoCheck"
    static let autoDownloadKey = "mcp.coop.updates.autoDownload"
    static let publicKeyInfoPlistKey = "SUPublicEDKey"
    static let feedURLInfoPlistKey = "SUFeedURL"
    static let unconfiguredPlaceholderPrefix = "REPLACE_WITH_"
    static let appBundleExtension = "app"
}

/// Внутренний мост делегата `SPUUpdaterDelegate`, изолирующий `Sparkle` от `package`-сигнатур `SparkleUpdateEngine`.
@MainActor
private final class SparkleUpdaterDelegateBridge: NSObject, SPUUpdaterDelegate {
    var channel: AppUpdateChannel = .defaultValue

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        _ = updater
        if let channelName = channel.sparkleChannelName {
            return [channelName]
        }
        return []
    }
}

/// Движок фоновых автообновлений `MCP COOP` поверх `Sparkle 2` с безопасным откатом в headless-окружении.
@MainActor
package final class SparkleUpdateEngine {
    private let userDefaults: UserDefaults
    private let hostBundle: Bundle
    private let delegateBridge = SparkleUpdaterDelegateBridge()
    private var preferences: AppUpdatePreferences
    private var updater: SPUUpdater?
    private var userDriver: SparkleCustomUserDriver?
    private var isStarted = false

    private let statusStreamStorage: AsyncStream<AppUpdateStatus>
    private let statusContinuation: AsyncStream<AppUpdateStatus>.Continuation

    package var statusStream: AsyncStream<AppUpdateStatus> {
        statusStreamStorage
    }

    package var currentPreferences: AppUpdatePreferences {
        preferences
    }

    package init(
        userDefaults: UserDefaults = .standard,
        hostBundle: Bundle = .main
    ) {
        self.userDefaults = userDefaults
        self.hostBundle = hostBundle
        self.preferences = Self.loadPreferences(from: userDefaults)

        let (stream, continuation) = AsyncStream.makeStream(of: AppUpdateStatus.self)
        self.statusStreamStorage = stream
        self.statusContinuation = continuation
        self.delegateBridge.channel = preferences.channel
    }

    /// Запускает фоновый движок `Sparkle 2`, если бандл содержит валидные `SUFeedURL` и `SUPublicEDKey`.
    package func startIfConfigured() {
        guard !isStarted, Self.hasValidSparkleConfiguration(in: hostBundle) else { return }

        let driver = SparkleCustomUserDriver { [weak self] status in
            self?.statusContinuation.yield(status)
        }
        driver.automaticallyDownloadsUpdates = preferences.automaticallyDownloadsUpdates
        driver.currentChannel = preferences.channel

        let instance = SPUUpdater(
            hostBundle: hostBundle,
            applicationBundle: hostBundle,
            userDriver: driver,
            delegate: delegateBridge
        )
        instance.automaticallyChecksForUpdates = preferences.automaticallyChecksForUpdates
        instance.automaticallyDownloadsUpdates = preferences.automaticallyDownloadsUpdates

        self.userDriver = driver
        self.updater = instance

        do {
            try instance.start()
            isStarted = true
        } catch {
            statusContinuation.yield(.failed(message: error.localizedDescription))
        }
    }

    /// Инициирует ручную проверку обновлений.
    package func checkForUpdates() {
        startIfConfigured()
        guard let updater, isStarted else {
            statusContinuation.yield(.upToDate(checkedAt: Date()))
            return
        }
        updater.checkForUpdates()
    }

    /// Подтверждает загрузку найденного или перезапуск уже загруженного в фоне обновления.
    package func confirmPendingUpdate() {
        userDriver?.respondToPendingChoice(.install)
    }

    /// Откладывает текущее обновление без пропуска версии.
    package func dismissUpdate() {
        userDriver?.respondToPendingChoice(.dismiss)
    }

    /// Пропускает текущую версию в Sparkle.
    package func skipUpdate() {
        userDriver?.respondToPendingChoice(.skip)
    }

    /// Сохраняет предпочтения обновлений и применяет их к живому `SPUUpdater`.
    package func applyPreferences(_ updated: AppUpdatePreferences) {
        preferences = updated
        delegateBridge.channel = updated.channel
        Self.savePreferences(updated, to: userDefaults)
        userDriver?.automaticallyDownloadsUpdates = updated.automaticallyDownloadsUpdates
        userDriver?.currentChannel = updated.channel
        updater?.automaticallyChecksForUpdates = updated.automaticallyChecksForUpdates
        updater?.automaticallyDownloadsUpdates = updated.automaticallyDownloadsUpdates
    }

    // MARK: - Персистентность и валидация конфигурации

    private static func hasValidSparkleConfiguration(in bundle: Bundle) -> Bool {
        guard bundle.bundleURL.pathExtension == SparklePreferencesKeys.appBundleExtension,
              let feedURL = bundle.object(forInfoDictionaryKey: SparklePreferencesKeys.feedURLInfoPlistKey) as? String,
              let publicKey = bundle.object(
                  forInfoDictionaryKey: SparklePreferencesKeys.publicKeyInfoPlistKey
              ) as? String
        else {
            return false
        }
        let trimmedFeed = feedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = publicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmedFeed.isEmpty
            && !trimmedKey.isEmpty
            && !trimmedKey.hasPrefix(SparklePreferencesKeys.unconfiguredPlaceholderPrefix)
    }

    private static func loadPreferences(from defaults: UserDefaults) -> AppUpdatePreferences {
        let fallback = AppUpdatePreferences.defaultValue
        let channelRaw = defaults.string(forKey: SparklePreferencesKeys.channelKey)
        let channel = channelRaw.flatMap(AppUpdateChannel.init(rawValue:)) ?? fallback.channel
        let autoCheck = defaults.object(forKey: SparklePreferencesKeys.autoCheckKey) as? Bool
            ?? fallback.automaticallyChecksForUpdates
        let autoDownload = defaults.object(forKey: SparklePreferencesKeys.autoDownloadKey) as? Bool
            ?? fallback.automaticallyDownloadsUpdates
        return AppUpdatePreferences(
            automaticallyChecksForUpdates: autoCheck,
            automaticallyDownloadsUpdates: autoDownload,
            channel: channel
        )
    }

    private static func savePreferences(_ preferences: AppUpdatePreferences, to defaults: UserDefaults) {
        defaults.set(preferences.channel.rawValue, forKey: SparklePreferencesKeys.channelKey)
        defaults.set(preferences.automaticallyChecksForUpdates, forKey: SparklePreferencesKeys.autoCheckKey)
        defaults.set(preferences.automaticallyDownloadsUpdates, forKey: SparklePreferencesKeys.autoDownloadKey)
    }
}

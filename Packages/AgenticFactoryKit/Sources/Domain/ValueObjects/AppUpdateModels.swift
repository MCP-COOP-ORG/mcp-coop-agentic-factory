// ABOUTME: Domain/ValueObjects/AppUpdateModels.swift
// ROLE: Доменные модели системы автообновлений приложения (каналы, версия, статус загрузки, настройки и URL changelog).
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Sparkle и платформенного I/O; только чистые Sendable-значения.
// CONTEXT: Единый доменный контракт между движком обновлений PlatformServices, стором PresentationState и UI тулбара/настроек.

package import Foundation

/// Канонические конечные точки доставки обновлений и публичной истории изменений `MCP COOP`.
package enum AppUpdateConstants {
    package static let changelogENURLString = "https://mcpcoop.org/docs/changelog/"
    package static let changelogRUURLString = "https://mcpcoop.org/ru/docs/changelog/"
    package static let betaChannelIdentifier = "beta"

    /// Возвращает URL страницы истории изменений на сайте с учётом выбранного языка интерфейса.
    package static func changelogURL(
        for languageCode: AppLanguageCode,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> URL? {
        let resolved = languageCode.resolved(preferredLanguages: preferredLanguages)
        return URL(string: resolved == .russian ? changelogRUURLString : changelogENURLString)
    }
}

/// Канал доставки обновлений приложения (`beta` для ранних сборок, `stable` для стабильных релизов).
package enum AppUpdateChannel: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case beta
    case stable

    /// Канал по умолчанию на этапе публичной бета-версии.
    package static let defaultValue: Self = .beta

    package var id: String {
        rawValue
    }

    /// Инициализирует канал из значения `sparkle:channel` в `appcast.xml` (`nil` соответствует `.stable`).
    package init(sparkleChannelName: String?) {
        self = sparkleChannelName == AppUpdateConstants.betaChannelIdentifier ? .beta : .stable
    }

    /// Имя канала для `sparkle:channel` в `appcast.xml` (`nil` соответствует каналу по умолчанию `stable`).
    package var sparkleChannelName: String? {
        switch self {
        case .beta:
            AppUpdateConstants.betaChannelIdentifier
        case .stable:
            nil
        }
    }
}

/// Текущая установленная версия приложения из `Info.plist` (`CFBundleShortVersionString` + `CFBundleVersion`).
package struct AppUpdateCurrentVersion: Equatable, Hashable, Sendable {
    private enum BundleInfoKeys {
        static let marketingVersion = "CFBundleShortVersionString"
        static let buildNumber = "CFBundleVersion"
    }

    private enum FallbackTokens {
        static let marketingVersion = "0.0.0-dev"
        static let buildNumber = "0"
    }

    package let marketingVersion: String
    package let buildNumber: String

    package init(marketingVersion: String, buildNumber: String) {
        self.marketingVersion = marketingVersion
        self.buildNumber = buildNumber
    }

    /// Компактная строка версии для отображения в настройках и поповере.
    package var displayLabel: String {
        if buildNumber.isEmpty {
            return "v\(marketingVersion)"
        }
        return "v\(marketingVersion) (\(buildNumber))"
    }

    /// Извлекает версию текущего бандла (`Bundle.main`) с безопасным откатом для headless-тестов.
    package static func current(from bundle: Bundle = .main) -> Self {
        let marketing = (bundle.object(forInfoDictionaryKey: BundleInfoKeys.marketingVersion) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let build = (bundle.object(forInfoDictionaryKey: BundleInfoKeys.buildNumber) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Self(
            marketingVersion: (marketing?.isEmpty == false ? marketing : nil) ?? FallbackTokens.marketingVersion,
            buildNumber: (build?.isEmpty == false ? build : nil) ?? FallbackTokens.buildNumber
        )
    }
}

/// Метаданные найденного релиза из `appcast.xml`.
package struct AppUpdateReleaseInfo: Equatable, Hashable, Sendable {
    package let version: String
    package let buildNumber: String
    package var releaseNotesSummary: String?
    package let changelogURL: URL?
    package let channel: AppUpdateChannel

    package init(
        version: String,
        buildNumber: String,
        releaseNotesSummary: String? = nil,
        changelogURL: URL? = nil,
        channel: AppUpdateChannel = .defaultValue
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.releaseNotesSummary = releaseNotesSummary
        self.changelogURL = changelogURL
        self.channel = channel
    }
}

/// Пользовательские предпочтения автообновлений (синхронизируются со `SPUUpdater` и `UserDefaults`).
package struct AppUpdatePreferences: Codable, Equatable, Hashable, Sendable {
    package var automaticallyChecksForUpdates: Bool
    package var automaticallyDownloadsUpdates: Bool
    package var channel: AppUpdateChannel

    package init(
        automaticallyChecksForUpdates: Bool = true,
        automaticallyDownloadsUpdates: Bool = true,
        channel: AppUpdateChannel = .defaultValue
    ) {
        self.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        self.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
        self.channel = channel
    }

    package static let defaultValue = Self()
}

/// Текущее состояние жизненного цикла фоновой проверки, загрузки и установки обновления.
package enum AppUpdateStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(checkedAt: Date?)
    case available(AppUpdateReleaseInfo)
    case downloading(AppUpdateReleaseInfo, progress: Double?)
    case extracting(AppUpdateReleaseInfo, progress: Double)
    case readyToInstall(AppUpdateReleaseInfo)
    case installing(AppUpdateReleaseInfo)
    case failed(message: String)

    /// Метаданные активного обновления, если релиз найден, загружается или готов к установке.
    package var activeRelease: AppUpdateReleaseInfo? {
        switch self {
        case let .available(info),
             let .downloading(info, _),
             let .extracting(info, _),
             let .readyToInstall(info),
             let .installing(info):
            info
        case .idle, .checking, .upToDate, .failed:
            nil
        }
    }

    /// Показывает ли верхний тулбар компактную пилюлю обновления (нулевой шум при `.idle` / `.upToDate`).
    package var showsToolbarPill: Bool {
        switch self {
        case .available, .downloading, .extracting, .readyToInstall, .installing:
            true
        case .idle, .checking, .upToDate, .failed:
            false
        }
    }

    /// Признак активной фоновой операции проверки, загрузки или установки.
    package var isBusy: Bool {
        switch self {
        case .checking, .downloading, .extracting, .installing:
            true
        case .idle, .upToDate, .available, .readyToInstall, .failed:
            false
        }
    }
}

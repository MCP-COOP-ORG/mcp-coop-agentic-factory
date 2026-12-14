// ABOUTME: DomainTests/AppUpdateModelsTests.swift
// ROLE: Модульные тесты доменных моделей автообновлений (каналы, URL changelog по локали, флаги статусов).
// BOUNDARIES: Чистые Swift Testing проверки без Sparkle, сети и файловой системы.
// CONTEXT: Гарантирует стабильность доменного контракта обновлений между PlatformServices, PresentationState и UI.

import Domain
import Foundation
import Testing

@Suite("AppUpdateModels")
struct AppUpdateModelsTests {
    @Test
    func `Changelog URL resolves EN and RU routes cleanly`() {
        let enURL = AppUpdateConstants.changelogURL(for: .english)
        let ruURL = AppUpdateConstants.changelogURL(for: .russian)
        let systemRU = AppUpdateConstants.changelogURL(for: .system, preferredLanguages: ["fr-FR", "ru-RU"])
        let systemEN = AppUpdateConstants.changelogURL(for: .system, preferredLanguages: ["en-US"])

        #expect(enURL?.absoluteString == AppUpdateConstants.changelogENURLString)
        #expect(ruURL?.absoluteString == AppUpdateConstants.changelogRUURLString)
        #expect(systemRU?.absoluteString == AppUpdateConstants.changelogRUURLString)
        #expect(systemEN?.absoluteString == AppUpdateConstants.changelogENURLString)
    }

    @Test
    func `Beta and stable channels map to expected Sparkle channel names`() {
        #expect(AppUpdateChannel.defaultValue == .beta)
        #expect(AppUpdateChannel.beta.sparkleChannelName == AppUpdateConstants.betaChannelIdentifier)
        #expect(AppUpdateChannel.stable.sparkleChannelName == nil)
        #expect(AppUpdateChannel(sparkleChannelName: AppUpdateConstants.betaChannelIdentifier) == .beta)
        #expect(AppUpdateChannel(sparkleChannelName: nil) == .stable)
    }

    @Test
    func `Update status flags control toolbar pill visibility and busy state`() {
        let release = AppUpdateReleaseInfo(version: "0.9.2-beta", buildNumber: "240", channel: .beta)

        #expect(!AppUpdateStatus.idle.showsToolbarPill)
        #expect(!AppUpdateStatus.checking.showsToolbarPill)
        #expect(!AppUpdateStatus.upToDate(checkedAt: nil).showsToolbarPill)
        #expect(!AppUpdateStatus.failed(message: "offline").showsToolbarPill)

        #expect(AppUpdateStatus.available(release).showsToolbarPill)
        #expect(AppUpdateStatus.downloading(release, progress: 0.4).showsToolbarPill)
        #expect(AppUpdateStatus.extracting(release, progress: 0.8).showsToolbarPill)
        #expect(AppUpdateStatus.readyToInstall(release).showsToolbarPill)
        #expect(AppUpdateStatus.installing(release).showsToolbarPill)

        #expect(AppUpdateStatus.checking.isBusy)
        #expect(AppUpdateStatus.downloading(release, progress: nil).isBusy)
        #expect(AppUpdateStatus.extracting(release, progress: 0.5).isBusy)
        #expect(AppUpdateStatus.installing(release).isBusy)
        #expect(!AppUpdateStatus.readyToInstall(release).isBusy)
        #expect(AppUpdateStatus.readyToInstall(release).activeRelease == release)
    }

    @Test
    func `Current version display label formats version and build number`() {
        let withBuild = AppUpdateCurrentVersion(marketingVersion: "0.9.1-beta", buildNumber: "237")
        let withoutBuild = AppUpdateCurrentVersion(marketingVersion: "0.9.1-beta", buildNumber: "")

        #expect(withBuild.displayLabel == "v0.9.1-beta (237)")
        #expect(withoutBuild.displayLabel == "v0.9.1-beta")
    }
}

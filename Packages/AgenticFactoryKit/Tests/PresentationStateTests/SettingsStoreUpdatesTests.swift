// ABOUTME: PresentationStateTests/SettingsStoreUpdatesTests.swift
// ROLE: Модульные тесты жизненного цикла автообновлений в SettingsStore и маршрутизации через AppUpdateActionPort.
// BOUNDARIES: @MainActor Swift Testing поверх заглушечного AppUpdateActionPort без Sparkle и сети.
// CONTEXT: Подтверждает корректность переходов статусов, переключения канала Beta/Stable и открытия changelog.

import Domain
import Foundation
import PresentationState
import Testing

@MainActor
private final class UpdatePortRecorder {
    var checkCount = 0
    var installCount = 0
    var downloadCount = 0
    var dismissCount = 0
    var skipCount = 0
    var appliedPreferences: [AppUpdatePreferences] = []
    var openedURLs: [URL] = []

    func makePort() -> AppUpdateActionPort {
        AppUpdateActionPort(
            checkForUpdates: { self.checkCount += 1 },
            installReadyUpdate: { self.installCount += 1 },
            downloadAvailableUpdate: { self.downloadCount += 1 },
            dismissUpdate: { self.dismissCount += 1 },
            skipUpdate: { self.skipCount += 1 },
            applyPreferences: { self.appliedPreferences.append($0) },
            openChangelog: { self.openedURLs.append($0) }
        )
    }
}

@Suite("SettingsStore Updates")
@MainActor
struct SettingsStoreUpdatesTests {
    @Test
    func `Background ready update installs in one click and routes through port`() async {
        let recorder = UpdatePortRecorder()
        let store = SettingsStore(
            updatePort: recorder.makePort(),
            currentAppVersion: AppUpdateCurrentVersion(marketingVersion: "0.9.1-beta", buildNumber: "237")
        )
        let release = AppUpdateReleaseInfo(version: "0.9.2-beta", buildNumber: "240", channel: .beta)

        await store.checkForAppUpdates()
        #expect(recorder.checkCount == 1)
        #expect(store.appUpdateStatus == .checking)

        store.applyAppUpdateStatus(.readyToInstall(release))
        #expect(store.appUpdateStatus.showsToolbarPill)

        await store.installReadyAppUpdate()
        #expect(recorder.installCount == 1)
        #expect(store.appUpdateStatus == .installing(release))
    }

    @Test
    func `Preferences channel switch and dismiss/skip update cleanly`() async {
        let recorder = UpdatePortRecorder()
        let store = SettingsStore(
            initialSnapshot: SettingsSnapshot(languageCode: .russian),
            updatePort: recorder.makePort()
        )
        let release = AppUpdateReleaseInfo(version: "0.9.2-beta", buildNumber: "240", channel: .beta)

        let updatedPrefs = AppUpdatePreferences(
            automaticallyChecksForUpdates: true,
            automaticallyDownloadsUpdates: false,
            channel: .stable
        )
        await store.setAppUpdatePreferences(updatedPrefs)
        #expect(store.appUpdatePreferences == updatedPrefs)
        #expect(recorder.appliedPreferences == [updatedPrefs])

        store.applyAppUpdateStatus(.available(release))
        await store.downloadAvailableAppUpdate()
        #expect(recorder.downloadCount == 1)
        #expect(store.appUpdateStatus == .downloading(release, progress: nil))

        store.applyAppUpdateStatus(.readyToInstall(release))
        await store.dismissAppUpdate()
        #expect(recorder.dismissCount == 1)
        #expect(store.appUpdateStatus == .idle)

        store.applyAppUpdateStatus(.readyToInstall(release))
        await store.skipAppUpdate()
        #expect(recorder.skipCount == 1)
        #expect(store.appUpdateStatus == .idle)

        await store.openAppChangelog()
        #expect(recorder.openedURLs.last?.absoluteString == AppUpdateConstants.changelogRUURLString)
    }
}

// ABOUTME: PlatformServices/Updates/SparkleCustomUserDriver.swift
// ROLE: Кастомный драйвер SPUUserDriver для Sparkle 2, переводящий события обновления в AppUpdateStatus без AppKit-окон.
// BOUNDARIES: Единственная точка обработки коллбэков SPUUserDriver; запрещены импорты SwiftUI и PresentationState.
// CONTEXT: Обеспечивает тихую фоновую загрузку и 1-клик перезапуск в нативном UI тулбара MCP COOP.

internal import Sparkle
import Domain
import Foundation

private enum SparkleDriverTokens {
    static let minimumProgress: Double = 0
    static let maximumProgress: Double = 1
    static let maxSummaryCharacters = 420
    static let htmlTagPattern = "<[^>]+>"
    static let whitespacePattern = "\\s+"
    static let truncationEllipsis = "…"
}

/// Кастомный `@MainActor`-драйвер `Sparkle 2`, заменяющий стандартные окна AppKit на реактивный поток
/// `AppUpdateStatus`.
@MainActor
final class SparkleCustomUserDriver: NSObject, SPUUserDriver {
    var automaticallyDownloadsUpdates: Bool = AppUpdatePreferences.defaultValue.automaticallyDownloadsUpdates
    var currentChannel: AppUpdateChannel = .defaultValue

    private let onStatusChange: @MainActor (AppUpdateStatus) -> Void

    private var activeRelease: AppUpdateReleaseInfo?
    private var pendingChoiceReply: ((SPUUserUpdateChoice) -> Void)?
    private var expectedDownloadBytes: UInt64 = 0
    private var receivedDownloadBytes: UInt64 = 0

    init(onStatusChange: @escaping @MainActor (AppUpdateStatus) -> Void) {
        self.onStatusChange = onStatusChange
        super.init()
    }

    // MARK: - Управляющие действия от UI

    func respondToPendingChoice(_ choice: SPUUserUpdateChoice) {
        guard let reply = pendingChoiceReply else { return }
        pendingChoiceReply = nil
        reply(choice)
    }

    // MARK: - SPUUserDriver

    func show(
        _ request: SPUUpdatePermissionRequest,
        reply: @escaping (SUUpdatePermissionResponse) -> Void
    ) {
        _ = request
        let response = SUUpdatePermissionResponse(
            automaticUpdateChecks: AppUpdatePreferences.defaultValue.automaticallyChecksForUpdates,
            sendSystemProfile: false
        )
        reply(response)
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        _ = cancellation
        onStatusChange(.checking)
    }

    func showUpdateFound(
        with appcastItem: SUAppcastItem,
        state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        let release = makeReleaseInfo(from: appcastItem)
        activeRelease = release

        switch state.stage {
        case .notDownloaded:
            if automaticallyDownloadsUpdates, !appcastItem.isInformationOnlyUpdate {
                onStatusChange(.downloading(release, progress: nil))
                reply(.install)
            } else {
                pendingChoiceReply = reply
                onStatusChange(.available(release))
            }
        case .downloaded, .installing:
            pendingChoiceReply = reply
            onStatusChange(.readyToInstall(release))
        @unknown default:
            pendingChoiceReply = reply
            onStatusChange(.available(release))
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        guard activeRelease != nil,
              let text = String(data: downloadData.data, encoding: .utf8),
              let summary = Self.plainTextSummary(from: text)
        else {
            return
        }
        activeRelease?.releaseNotesSummary = summary
    }

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {
        _ = error
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        _ = error
        activeRelease = nil
        pendingChoiceReply = nil
        onStatusChange(.upToDate(checkedAt: Date()))
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        pendingChoiceReply = nil
        onStatusChange(.failed(message: error.localizedDescription))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        _ = cancellation
        expectedDownloadBytes = 0
        receivedDownloadBytes = 0
        if let release = activeRelease {
            onStatusChange(.downloading(release, progress: nil))
        }
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedDownloadBytes = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedDownloadBytes &+= length
        guard let release = activeRelease else { return }
        let progress: Double? = if expectedDownloadBytes > 0 {
            Self.clampedProgress(Double(receivedDownloadBytes) / Double(expectedDownloadBytes))
        } else {
            nil
        }
        onStatusChange(.downloading(release, progress: progress))
    }

    func showDownloadDidStartExtractingUpdate() {
        if let release = activeRelease {
            onStatusChange(.extracting(release, progress: SparkleDriverTokens.minimumProgress))
        }
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        guard let release = activeRelease else { return }
        onStatusChange(.extracting(release, progress: Self.clampedProgress(progress)))
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        pendingChoiceReply = reply
        let release = activeRelease ?? AppUpdateReleaseInfo(
            version: "",
            buildNumber: "",
            channel: currentChannel
        )
        onStatusChange(.readyToInstall(release))
    }

    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool,
        retryTerminatingApplication: @escaping () -> Void
    ) {
        _ = applicationTerminated
        _ = retryTerminatingApplication
        if let release = activeRelease {
            onStatusChange(.installing(release))
        }
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        _ = relaunched
        activeRelease = nil
        pendingChoiceReply = nil
        onStatusChange(.idle)
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        pendingChoiceReply = nil
    }

    // MARK: - Преобразование SUAppcastItem

    private func makeReleaseInfo(from item: SUAppcastItem) -> AppUpdateReleaseInfo {
        AppUpdateReleaseInfo(
            version: item.displayVersionString,
            buildNumber: item.versionString,
            releaseNotesSummary: item.itemDescription.flatMap(Self.plainTextSummary(from:)),
            changelogURL: item.releaseNotesURL ?? item.infoURL,
            channel: AppUpdateChannel(sparkleChannelName: item.channel)
        )
    }

    private static func clampedProgress(_ value: Double) -> Double {
        min(SparkleDriverTokens.maximumProgress, max(SparkleDriverTokens.minimumProgress, value))
    }

    /// Преобразует HTML/Markdown-описание из `appcast.xml` в чистый компактный текст для поповера.
    static func plainTextSummary(from rawText: String) -> String? {
        let stripped = rawText
            .replacingOccurrences(of: SparkleDriverTokens.htmlTagPattern, with: " ", options: .regularExpression)
            .replacingOccurrences(of: SparkleDriverTokens.whitespacePattern, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return nil }
        if stripped.count <= SparkleDriverTokens.maxSummaryCharacters {
            return stripped
        }
        let endIndex = stripped.index(stripped.startIndex, offsetBy: SparkleDriverTokens.maxSummaryCharacters)
        return String(stripped[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            + SparkleDriverTokens.truncationEllipsis
    }
}

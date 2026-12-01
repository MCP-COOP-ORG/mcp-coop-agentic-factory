// ABOUTME: EngineSandbox/BrowserSandbox/QuarantinedWebDownloadHandler.swift
// ROLE: Карантинный обработчик веб-загрузок WKDownloadDelegate с трёхуровневым лимитом 10 МБ и сохранением в SessionArtifactStore (0o600).
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI и запись скачанных файлов в пользовательский каталог ~/Downloads.
// CONTEXT: Принимает перехваченные WKDownload от HardenedWebViewSessionController+Delegates и изолирует файлы в хранилище артефактов сессии.

package import Domain
package import Foundation
internal import WebKit
import Darwin

/// Делегат карантинного приёма веб-загрузок `WKDownloadDelegate` без загрязнения `~/Downloads`.
/// Контролирует лимит `10 MB` (`SandboxTokens.maxBrowserDownloadBytes`) на этапе заголовков, по `Progress` и через
/// `lstat` перед записью в `SessionArtifactStore`.
@MainActor
package final class QuarantinedWebDownloadHandler: NSObject {
    private enum DownloadTokens {
        static let minimumLimitBytes: Int64 = 1
        static let stagingNameSeparator = "-"
        static let stagingDirectoryFailurePrefix = "Unable to create download staging directory: "
        static let missingStagingFileMessage = "Downloaded staging file is missing."
        static let nonRegularStagingFileMessage = "Downloaded staging item is not a regular file."
        static let readStagingFailurePrefix = "Failed to read staged download bytes: "
        static let emptySanitizedNameMessage = "Sanitized download filename is empty."
        static let quarantineFailurePrefix = "Failed to quarantine download: "
    }

    struct TrackedDownloadContext {
        weak var download: WKDownload?
        let stagingFileURL: URL
        let suggestedFilename: String
        var progressObservation: NSKeyValueObservation?
        var cancelledForSizeLimitBytes: Int64?
    }

    package typealias DownloadApprovalHandler = @Sendable (
        _ sessionID: UUID,
        _ suggestedFilename: String,
        _ byteCount: Int64
    ) async -> Bool

    let sessionID: UUID
    let actorTag: AgentActorTag
    let maxDownloadBytes: Int64
    let downloadPolicyProvider: @MainActor () -> BrowserDownloadPolicy
    let downloadApprovalHandler: DownloadApprovalHandler?
    let artifactStore: any SessionArtifactStoring
    private let auditLogger: any SecurityAuditLogging?
    private let stagingDirectoryURL: URL
    private let redirectValidator: @MainActor (URL) -> Result<URL, BrowserSandboxError>
    let onArtifactQuarantined: @MainActor (AgentArtifactItem) -> Void
    private let onDownloadRejected: @MainActor (BrowserSandboxError) -> Void

    private var activeDownloads: [ObjectIdentifier: TrackedDownloadContext] = [:]
    var isInvalidated = false
    package private(set) var lastRecordedError: BrowserSandboxError?

    package init(
        sessionID: UUID,
        actorTag: AgentActorTag = .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
        maxDownloadBytes: Int64 = SandboxTokens.maxBrowserDownloadBytes,
        downloadPolicy: BrowserDownloadPolicy = .quarantineWithApproval,
        downloadPolicyProvider: (@MainActor () -> BrowserDownloadPolicy)? = nil,
        downloadApprovalHandler: DownloadApprovalHandler? = nil,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore.ephemeralFallback(),
        auditLogger: any SecurityAuditLogging? = nil,
        stagingDirectoryURL: URL? = nil,
        redirectValidator: @escaping @MainActor (URL) -> Result<URL, BrowserSandboxError>,
        onArtifactQuarantined: @escaping @MainActor (AgentArtifactItem) -> Void,
        onDownloadRejected: @escaping @MainActor (BrowserSandboxError) -> Void = { _ in }
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.maxDownloadBytes = max(DownloadTokens.minimumLimitBytes, maxDownloadBytes)
        self.downloadPolicyProvider = downloadPolicyProvider ?? { downloadPolicy }
        self.downloadApprovalHandler = downloadApprovalHandler
        self.artifactStore = artifactStore
        self.auditLogger = auditLogger
        self.stagingDirectoryURL = stagingDirectoryURL
            ?? SandboxTokens.browserDownloadStagingDirectoryURL(
                sessionID: sessionID,
                sessionsRootURL: artifactStore.sessionsRootURL
            )
        self.redirectValidator = redirectValidator
        self.onArtifactQuarantined = onArtifactQuarantined
        self.onDownloadRejected = onDownloadRejected
        super.init()
    }

    isolated deinit {
        cancelAllDownloads()
    }

    /// Отменяет все активные `WKDownload`, снимает KVO-подписки и удаляет временные файлы staging.
    package func cancelAllDownloads() {
        isInvalidated = true
        let contexts = Array(activeDownloads.values)
        activeDownloads.removeAll()
        for context in contexts {
            context.progressObservation?.invalidate()
            context.download?.cancel { _ in }
            try? FileManager.default.removeItem(at: context.stagingFileURL)
        }
    }

    // MARK: - Детерминированная подготовка и финализация карантинного скачивания

    /// Проверяет ожидаемый размер `expectedContentLength` и выделяет несуществующий путь во временной папке `0o700`.
    package func prepareStagingDestination(
        expectedContentLength: Int64,
        suggestedFilename: String
    ) -> URL? {
        if downloadPolicyProvider() == .denyAll {
            recordFailure(.navigationFailed("Browser downloads are blocked by project policy (denyAll)."))
            recordPolicyBlockedAudit(
                summary: "Browser download '\(suggestedFilename)' blocked by denyAll policy.",
                target: suggestedFilename
            )
            return nil
        }
        if expectedContentLength > maxDownloadBytes {
            recordFailure(.downloadExceedsSizeLimit(expectedContentLength))
            return nil
        }

        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: stagingDirectoryURL)
        } catch {
            recordFailure(
                .navigationFailed("\(DownloadTokens.stagingDirectoryFailurePrefix)\(error.localizedDescription)")
            )
            return nil
        }

        let cleanName = Self.sanitizedDownloadFileName(from: suggestedFilename)
        let uniqueStagingName = "\(UUID().uuidString)\(DownloadTokens.stagingNameSeparator)\(cleanName)"
        let destinationURL = stagingDirectoryURL.appendingPathComponent(uniqueStagingName, isDirectory: false)
        try? FileManager.default.removeItem(at: destinationURL)
        return destinationURL
    }

    /// Проверяет завершённый временный файл через `lstat`, переносит его в `SessionArtifactStore` (`0o600` без `+x`) и
    /// удаляет временную копию.
    @discardableResult
    package func finalizeStagedDownload(
        at stagingFileURL: URL,
        suggestedFilename: String
    ) -> Result<AgentArtifactItem, BrowserSandboxError> {
        defer {
            try? FileManager.default.removeItem(at: stagingFileURL)
        }

        let data: Data
        switch readValidatedStagingData(at: stagingFileURL) {
        case let .success(loadedData):
            data = loadedData
        case let .failure(error):
            return .failure(error)
        }

        let sanitizedName = Self.sanitizedDownloadFileName(from: suggestedFilename)
        let kind = AgentArtifactKind.classifyFileName(sanitizedName, forUserAttachment: true)

        do {
            let quarantinedItem = try artifactStore.storeGeneratedArtifact(
                fileName: sanitizedName,
                kind: kind,
                data: data,
                sessionID: sessionID,
                actorTag: actorTag
            )
            lastRecordedError = nil
            onArtifactQuarantined(quarantinedItem)
            return .success(quarantinedItem)
        } catch let storeError as SessionArtifactStoreError {
            let mappedError: BrowserSandboxError = switch storeError {
            case let .fileTooLarge(byteCount, _):
                .downloadExceedsSizeLimit(Int64(byteCount))
            case .emptySanitizedFileName:
                .navigationFailed(DownloadTokens.emptySanitizedNameMessage)
            }
            recordFailure(mappedError)
            return .failure(mappedError)
        } catch {
            let err = BrowserSandboxError
                .navigationFailed("\(DownloadTokens.quarantineFailurePrefix)\(error.localizedDescription)")
            recordFailure(err)
            return .failure(err)
        }
    }

    private func readValidatedStagingData(at stagingFileURL: URL) -> Result<Data, BrowserSandboxError> {
        var statBuffer = Darwin.stat()
        // Передача локального буфера stat по адресу валидна на время синхронного вызова Darwin.lstat.
        guard unsafe Darwin.lstat(stagingFileURL.path, &statBuffer) == 0 else {
            let err = BrowserSandboxError.navigationFailed(DownloadTokens.missingStagingFileMessage)
            recordFailure(err)
            return .failure(err)
        }

        let fileMode = statBuffer.st_mode & S_IFMT
        guard fileMode == S_IFREG else {
            let err = BrowserSandboxError.navigationFailed(DownloadTokens.nonRegularStagingFileMessage)
            recordFailure(err)
            return .failure(err)
        }

        let actualSize = Int64(max(0, statBuffer.st_size))
        guard actualSize <= maxDownloadBytes else {
            let err = BrowserSandboxError.downloadExceedsSizeLimit(actualSize)
            recordFailure(err)
            return .failure(err)
        }

        let data: Data
        do {
            data = try Data(contentsOf: stagingFileURL)
        } catch {
            let err = BrowserSandboxError
                .navigationFailed("\(DownloadTokens.readStagingFailurePrefix)\(error.localizedDescription)")
            recordFailure(err)
            return .failure(err)
        }

        guard Int64(data.count) <= maxDownloadBytes else {
            let err = BrowserSandboxError.downloadExceedsSizeLimit(Int64(data.count))
            recordFailure(err)
            return .failure(err)
        }

        return .success(data)
    }

    private func cancelOversizedInFlightDownload(_ download: WKDownload, observedBytes: Int64) {
        let key = ObjectIdentifier(download)
        guard var context = activeDownloads[key], context.cancelledForSizeLimitBytes == nil else {
            return
        }
        context.cancelledForSizeLimitBytes = observedBytes
        context.progressObservation?.invalidate()
        context.progressObservation = nil
        activeDownloads[key] = context

        download.cancel { [weak self] _ in
            guard let self else { return }
            if let removed = self.activeDownloads.removeValue(forKey: key) {
                try? FileManager.default.removeItem(at: removed.stagingFileURL)
            }
        }
        recordFailure(.downloadExceedsSizeLimit(observedBytes))
    }

    func recordFailure(_ error: BrowserSandboxError) {
        lastRecordedError = error
        onDownloadRejected(error)
    }

    func recordClearSuccess() {
        lastRecordedError = nil
    }

    func recordPolicyBlockedAudit(summary: String, target: String) {
        guard let auditLogger else { return }
        let targetSessionID = sessionID
        Task {
            await auditLogger.record(
                SecurityAuditEvent(
                    sessionID: targetSessionID,
                    kind: .browserPolicyBlocked,
                    summary: summary,
                    target: target,
                    tier: nil
                )
            )
        }
    }

    static func sanitizedDownloadFileName(from rawSuggestedName: String) -> String {
        let sanitized = InspectorFileSyntaxTokens.sanitizeArtifactFileName(rawSuggestedName)
        return sanitized.isEmpty ? SandboxTokens.browserDownloadFallbackFileName : sanitized
    }
}

// MARK: - Внутреннее соответствие WKDownloadDelegate

extension QuarantinedWebDownloadHandler: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping @MainActor (URL?) -> Void
    ) {
        guard let destinationURL = prepareStagingDestination(
            expectedContentLength: response.expectedContentLength,
            suggestedFilename: suggestedFilename
        ) else {
            completionHandler(nil)
            return
        }

        let key = ObjectIdentifier(download)
        let limit = maxDownloadBytes
        let observation = download.progress.observe(\.completedUnitCount, options: [.new]) { [
            weak self,
            weak download
        ] progress, _ in
            let completed = progress.completedUnitCount
            let total = progress.totalUnitCount
            let observedBytes = max(completed, total)
            guard observedBytes > limit else { return }
            Task { @MainActor [weak self, weak download] in
                guard let self, let download else { return }
                self.cancelOversizedInFlightDownload(download, observedBytes: observedBytes)
            }
        }

        activeDownloads[key] = TrackedDownloadContext(
            download: download,
            stagingFileURL: destinationURL,
            suggestedFilename: suggestedFilename,
            progressObservation: observation,
            cancelledForSizeLimitBytes: nil
        )
        completionHandler(destinationURL)
    }

    func download(
        _ download: WKDownload,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        decisionHandler: @escaping @MainActor (WKDownload.RedirectPolicy) -> Void
    ) {
        guard let targetURL = request.url else {
            decisionHandler(.cancel)
            return
        }
        switch redirectValidator(targetURL) {
        case .success:
            decisionHandler(.allow)
        case let .failure(policyError):
            recordFailure(policyError)
            decisionHandler(.cancel)
        }
    }

    func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        guard let context = activeDownloads.removeValue(forKey: key) else {
            return
        }
        context.progressObservation?.invalidate()

        if let exceededBytes = context.cancelledForSizeLimitBytes {
            try? FileManager.default.removeItem(at: context.stagingFileURL)
            recordFailure(.downloadExceedsSizeLimit(exceededBytes))
            return
        }

        Task { @MainActor [weak self] in
            await self?.finalizeCompletedDownloadAsync(context)
        }
    }

    func download(
        _ download: WKDownload,
        didFailWithError error: any Error,
        resumeData: Data?
    ) {
        let key = ObjectIdentifier(download)
        if let context = activeDownloads.removeValue(forKey: key) {
            context.progressObservation?.invalidate()
            try? FileManager.default.removeItem(at: context.stagingFileURL)
            if context.cancelledForSizeLimitBytes != nil {
                return
            }
        }
        recordFailure(.navigationFailed(error.localizedDescription))
    }
}

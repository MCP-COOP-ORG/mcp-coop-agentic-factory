//
//  QuarantinedWebDownloadHandler.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Browser
//  Карантинный обработчик загрузок WKDownloadDelegate: приём во временный staging-файл 0o700, трёхуровневый контроль потолка 10 MB (Content-Length + live Progress + финальный lstat) и атомарное сохранение в SessionArtifactStore с правами 0o600 без +x (AC-5 / @MainActor)
//

import Darwin
import Foundation
import WebKit

/// Делегат карантинного приёма веб-загрузок `WKDownloadDelegate` без загрязнения `~/Downloads` (`AC-5`).
/// Контролирует лимит `10 MB` (`SandboxTokens.maxBrowserDownloadBytes`) на этапе заголовков, в реальном времени по `Progress` и перед записью в `SessionArtifactStore`.
@MainActor
public final class QuarantinedWebDownloadHandler: NSObject, WKDownloadDelegate {
    private struct TrackedDownloadContext {
        let stagingFileURL: URL
        let suggestedFilename: String
        var progressObservation: NSKeyValueObservation?
        var cancelledForSizeLimitBytes: Int64?
    }

    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let maxDownloadBytes: Int64
    private let artifactStore: any SessionArtifactStoring
    private let stagingDirectoryURL: URL
    private let redirectValidator: @MainActor (URL) -> Result<URL, BrowserSandboxError>
    private let onArtifactQuarantined: @MainActor (AgentArtifactItem) -> Void
    private let onDownloadRejected: @MainActor (BrowserSandboxError) -> Void

    private var activeDownloads: [ObjectIdentifier: TrackedDownloadContext] = [:]
    public private(set) var lastRecordedError: BrowserSandboxError?

    public init(
        sessionID: UUID,
        actorTag: AgentActorTag = .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
        maxDownloadBytes: Int64 = SandboxTokens.maxBrowserDownloadBytes,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        stagingDirectoryURL: URL? = nil,
        redirectValidator: @escaping @MainActor (URL) -> Result<URL, BrowserSandboxError>,
        onArtifactQuarantined: @escaping @MainActor (AgentArtifactItem) -> Void,
        onDownloadRejected: @escaping @MainActor (BrowserSandboxError) -> Void = { _ in }
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.maxDownloadBytes = max(1, maxDownloadBytes)
        self.artifactStore = artifactStore
        self.stagingDirectoryURL = stagingDirectoryURL
            ?? SandboxTokens.browserDownloadStagingDirectoryURL(sessionID: sessionID)
        self.redirectValidator = redirectValidator
        self.onArtifactQuarantined = onArtifactQuarantined
        self.onDownloadRejected = onDownloadRejected
        super.init()
    }

    // MARK: - Детерминированная подготовка и финализация карантинного скачивания (AC-5)

    /// Проверяет ожидаемый размер `expectedContentLength` и выделяет несуществующий путь во временной папке `0o700`.
    public func prepareStagingDestination(
        expectedContentLength: Int64,
        suggestedFilename: String
    ) -> URL? {
        if expectedContentLength > maxDownloadBytes {
            recordFailure(.downloadExceedsSizeLimit(expectedContentLength))
            return nil
        }

        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: stagingDirectoryURL)
        } catch {
            recordFailure(.navigationFailed("Unable to create download staging directory: \(error.localizedDescription)"))
            return nil
        }

        let cleanName = Self.sanitizedDownloadFileName(from: suggestedFilename)
        let uniqueStagingName = "\(UUID().uuidString)-\(cleanName)"
        let destinationURL = stagingDirectoryURL.appendingPathComponent(uniqueStagingName, isDirectory: false)
        try? FileManager.default.removeItem(at: destinationURL)
        return destinationURL
    }

    /// Проверяет завершённый временный файл через `lstat` (отказ на симлинках и `> 10 MB`), переносит его в `SessionArtifactStore` (`0o600` без `+x`) и удаляет временную копию.
    @discardableResult
    public func finalizeStagedDownload(
        at stagingFileURL: URL,
        suggestedFilename: String
    ) -> Result<AgentArtifactItem, BrowserSandboxError> {
        defer {
            try? FileManager.default.removeItem(at: stagingFileURL)
        }

        var statBuffer = Darwin.stat()
        guard Darwin.lstat(stagingFileURL.path, &statBuffer) == 0 else {
            let err = BrowserSandboxError.navigationFailed("Downloaded staging file is missing.")
            recordFailure(err)
            return .failure(err)
        }

        let fileMode = statBuffer.st_mode & S_IFMT
        guard fileMode == S_IFREG else {
            let err = BrowserSandboxError.navigationFailed("Downloaded staging item is not a regular file.")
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
            let err = BrowserSandboxError.navigationFailed("Failed to read staged download bytes: \(error.localizedDescription)")
            recordFailure(err)
            return .failure(err)
        }

        guard Int64(data.count) <= maxDownloadBytes else {
            let err = BrowserSandboxError.downloadExceedsSizeLimit(Int64(data.count))
            recordFailure(err)
            return .failure(err)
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
            let mappedError: BrowserSandboxError
            switch storeError {
            case let .fileTooLarge(byteCount, _):
                mappedError = .downloadExceedsSizeLimit(Int64(byteCount))
            case .emptySanitizedFileName:
                mappedError = .navigationFailed("Sanitized download filename is empty.")
            }
            recordFailure(mappedError)
            return .failure(mappedError)
        } catch {
            let err = BrowserSandboxError.navigationFailed("Failed to quarantine download: \(error.localizedDescription)")
            recordFailure(err)
            return .failure(err)
        }
    }

    // MARK: - Реализация WKDownloadDelegate

    public func download(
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
        let observation = download.progress.observe(\.completedUnitCount, options: [.new]) { [weak self, weak download] progress, _ in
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
            stagingFileURL: destinationURL,
            suggestedFilename: suggestedFilename,
            progressObservation: observation,
            cancelledForSizeLimitBytes: nil
        )
        completionHandler(destinationURL)
    }

    public func download(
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

    public func downloadDidFinish(_ download: WKDownload) {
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

        _ = finalizeStagedDownload(
            at: context.stagingFileURL,
            suggestedFilename: context.suggestedFilename
        )
    }

    public func download(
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

    // MARK: - Приватные утилиты отмены и санитизации имени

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

    private func recordFailure(_ error: BrowserSandboxError) {
        lastRecordedError = error
        onDownloadRejected(error)
    }

    private static func sanitizedDownloadFileName(from rawSuggestedName: String) -> String {
        let sanitized = InspectorFileSyntaxTokens.sanitizeArtifactFileName(rawSuggestedName)
        return sanitized.isEmpty ? SandboxTokens.browserDownloadFallbackFileName : sanitized
    }
}

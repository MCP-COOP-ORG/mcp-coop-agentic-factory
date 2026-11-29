// ABOUTME: EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Lifecycle.swift
// ROLE: Управление жизненным циклом WKWebView (invalidate, отмена навигации, скриншоты PNG и staging загрузок вне @MainActor).
// BOUNDARIES: Запрещены SwiftUI и блокирующий PNG/дисковый I/O на @MainActor; @concurrent используется для кодирования и копирования файлов.
// CONTEXT: Выделенное расширение HardenedWebViewSessionController в модуле EngineSandbox (BrowserSandbox).

package import Domain
package import Foundation
package import WebKit
internal import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

extension HardenedWebViewSessionController {
    // MARK: - Явный teardown жизненного цикла и защита от утечки CheckedContinuation

    /// Освобождает делегаты, KVO-наблюдатели, content rules, активные загрузки, continuation и staging-директорию.
    package func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        performSynchronousTeardown()
        onArtifactProduced = nil
        onTelemetryUpdated = nil
        onHostFactsUpdated = nil
        try? FileManager.default.removeItem(at: uploadStagingDirectoryURL)
    }

    func performSynchronousTeardown() {
        inFlightNavigationID = nil
        webView.stopLoading()
        completeInFlightNavigation(
            with: .failure(BrowserSandboxError.navigationFailed(SessionTokens.sessionClosedMessage))
        )
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeAllContentRuleLists()
        for observation in kvoObservations {
            observation.invalidate()
        }
        kvoObservations.removeAll()
        downloadHandler.cancelAllDownloads()
        stagedUploadFileURLs.removeAll()
        // Удаление WKWebView из родительского представления безопасно на @MainActor при завершении сессии.
        if (unsafe webView.superview) != nil {
            webView.removeFromSuperview()
        }
    }

    func performNavigationLoad(_ triggerLoad: @MainActor () -> WKNavigation?) async throws {
        try Task.checkCancellation()
        guard !isInvalidated else {
            throw BrowserSandboxError.navigationFailed(SessionTokens.sessionClosedMessage)
        }
        completeInFlightNavigation(
            with: .failure(BrowserSandboxError.navigationFailed(SessionTokens.supersededNavigationMessage))
        )
        let generation = UUID()
        inFlightNavigationID = generation

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                guard !isInvalidated else {
                    continuation.resume(
                        throwing: BrowserSandboxError.navigationFailed(SessionTokens.sessionClosedMessage)
                    )
                    return
                }
                self.inFlightContinuation = continuation
                _ = triggerLoad()
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelInFlightNavigation(matching: generation)
            }
        }
    }

    private func cancelInFlightNavigation(matching generation: UUID) {
        guard inFlightNavigationID == generation else { return }
        inFlightNavigationID = nil
        webView.stopLoading()
        completeInFlightNavigation(with: .failure(CancellationError()))
    }

    func completeInFlightNavigation(with result: Result<Void, any Error>) {
        inFlightNavigationID = nil
        guard let continuation = inFlightContinuation else { return }
        inFlightContinuation = nil
        continuation.resume(with: result)
    }

    // MARK: - Карантин PNG-скриншотов и staging-файлов вне @MainActor

    private struct ScreenshotStoreInput: Sendable {
        let cgImage: CGImage?
        let tiffFallbackData: Data?
        let fileName: String
        let sessionID: UUID
        let actorTag: AgentActorTag
        let artifactStore: any SessionArtifactStoring
    }

    package func captureScreenshotToArtifacts(sessionID targetSessionID: UUID) async throws -> AgentArtifactItem {
        var temporaryOffscreenWindow: NSWindow?
        // Чтение unowned-свойства NSView.window безопасно на @MainActor при живом экземпляре WKWebView.
        if (unsafe webView.window) == nil, (unsafe webView.superview) == nil {
            let offscreen = NSWindow(
                contentRect: CGRect(origin: .zero, size: viewportSize),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            offscreen.isReleasedWhenClosed = false
            offscreen.contentView = webView
            webView.layoutSubtreeIfNeeded()
            temporaryOffscreenWindow = offscreen
        }
        defer {
            if let temporaryOffscreenWindow {
                temporaryOffscreenWindow.contentView = nil
                temporaryOffscreenWindow.close()
            }
        }

        let snapshotConfig = WKSnapshotConfiguration()
        snapshotConfig.snapshotWidth = NSNumber(value: Int(viewportSize.width))
        let image: NSImage
        do {
            image = try await webView.takeSnapshot(configuration: snapshotConfig)
        } catch {
            throw BrowserSandboxError
                .navigationFailed("\(SessionTokens.snapshotCaptureFailurePrefix)\(error.localizedDescription)")
        }

        // NSImage.cgImage использует указатель на NSRect.
        let cgImage = unsafe image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let tiffFallbackData: Data? = (cgImage == nil) ? image.tiffRepresentation : nil
        let fileName = "\(SandboxTokens.browserScreenshotFilePrefix)\(UUID().uuidString.lowercased())\(SessionTokens.dotSeparator)\(SandboxTokens.browserScreenshotFileExtension)"
        let stored = try await Self.encodeAndStoreScreenshotOffMainActor(
            ScreenshotStoreInput(
                cgImage: cgImage,
                tiffFallbackData: tiffFallbackData,
                fileName: fileName,
                sessionID: targetSessionID,
                actorTag: actorTag,
                artifactStore: artifactStore
            )
        )
        if let path = stored.artifactFilePath {
            latestScreenshotPath = path
        }
        onArtifactProduced?(stored)
        return stored
    }

    @concurrent
    private static func encodeAndStoreScreenshotOffMainActor(
        _ input: ScreenshotStoreInput
    ) async throws -> AgentArtifactItem {
        let pngData: Data
        if let cgImage = input.cgImage, let encoded = encodePNGData(from: cgImage) {
            pngData = encoded
        } else if let tiffData = input.tiffFallbackData,
                  let bitmapRep = NSBitmapImageRep(data: tiffData),
                  let encoded = bitmapRep.representation(using: .png, properties: [:]) {
            pngData = encoded
        } else {
            throw BrowserSandboxError.navigationFailed(SessionTokens.pngEncodingFailureMessage)
        }

        do {
            return try input.artifactStore.storeGeneratedArtifact(
                fileName: input.fileName,
                kind: .image,
                data: pngData,
                sessionID: input.sessionID,
                actorTag: input.actorTag
            )
        } catch {
            throw BrowserSandboxError
                .navigationFailed("\(SessionTokens.screenshotStoreFailurePrefix)\(error.localizedDescription)")
        }
    }

    private nonisolated static func encodePNGData(from cgImage: CGImage) -> Data? {
        guard let mutableData = CFDataCreateMutable(nil, 0),
              let destination = CGImageDestinationCreateWithData(
                  mutableData,
                  UTType.png.identifier as CFString,
                  1,
                  nil
              ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }

    @discardableResult
    package func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] {
        let staged = try Self.stageUploadFilesSync(fileURLs, into: uploadStagingDirectoryURL)
        stagedUploadFileURLs = staged
        return staged
    }

    @discardableResult
    package func stageUploadFilesAsync(_ fileURLs: [URL]) async throws -> [URL] {
        let staged = try await Self.stageUploadFilesOffMainActor(fileURLs, into: uploadStagingDirectoryURL)
        stagedUploadFileURLs = staged
        return staged
    }

    @concurrent
    private static func stageUploadFilesOffMainActor(
        _ fileURLs: [URL],
        into stagingDirectoryURL: URL
    ) async throws -> [URL] {
        try stageUploadFilesSync(fileURLs, into: stagingDirectoryURL)
    }

    private nonisolated static func stageUploadFilesSync(
        _ fileURLs: [URL],
        into stagingDirectoryURL: URL
    ) throws -> [URL] {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: stagingDirectoryURL)
        var staged: [URL] = []

        for candidateURL in fileURLs {
            guard !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: candidateURL) else {
                throw BrowserSandboxError.navigationFailed(
                    "\(SessionTokens.uploadProtectedBlockedPrefix)\(candidateURL.lastPathComponent)\(SessionTokens.uploadProtectedBlockedSuffix)"
                )
            }
            var statBuf = Darwin.stat()
            // Передача локального буфера stat по адресу валидна на время синхронного вызова Darwin.lstat.
            guard unsafe Darwin.lstat(candidateURL.path, &statBuf) == 0, (statBuf.st_mode & S_IFMT) == S_IFREG else {
                throw BrowserSandboxError.navigationFailed(SessionTokens.uploadNonRegularMessage)
            }
            let fileBytes = Int64(max(0, statBuf.st_size))
            guard fileBytes <= SandboxTokens.maxBrowserDownloadBytes else {
                throw BrowserSandboxError.downloadExceedsSizeLimit(fileBytes)
            }

            let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(candidateURL.lastPathComponent)
            guard !sanitizedName.isEmpty else { continue }
            let data = try Data(contentsOf: candidateURL)
            let targetURL = stagingDirectoryURL.appendingPathComponent(
                "\(UUID().uuidString)\(SessionTokens.stagingNameSeparator)\(sanitizedName)",
                isDirectory: false
            )
            try data.write(to: targetURL, options: .atomic)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
            staged.append(targetURL)
        }
        return staged
    }

    /// Однократно выдаёт подготовленные staging-файлы для `<input type="file">` без вызова системного `NSOpenPanel`.
    package func consumeStagedUploadFilesForOpenPanel(allowsMultipleSelection: Bool) -> [URL]? {
        guard !stagedUploadFileURLs.isEmpty else { return nil }
        let available = stagedUploadFileURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        stagedUploadFileURLs.removeAll()
        guard !available.isEmpty else { return nil }
        return allowsMultipleSelection ? available : [available[0]]
    }
}

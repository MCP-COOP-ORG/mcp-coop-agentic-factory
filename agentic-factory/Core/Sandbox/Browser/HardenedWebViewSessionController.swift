//
//  HardenedWebViewSessionController.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Browser
//  Эфемерный контроллер сессии защищённого браузера WKWebView: nonPersistent хранилище, блокировка попапов/алёртов/Finder, Split-Horizon политика, скриншоты в SessionArtifactStore и реестр <browser_host_facts> (AC-2 .. AC-8 / @MainActor)
//

import AppKit
import Darwin
import Foundation
import WebKit

/// Расширение доменного контракта для слоёв `Core` и `Features` (`AgentBrowserModalView`), предоставляющее доступ к живому экземпляру `WKWebView` без утечки `import WebKit` в `Domain`.
@MainActor
public protocol HardenedWebViewProviding: HardenedWebViewSessionControlling {
    var webView: WKWebView { get }
}

/// Боевая реализация эфемерного контроллера браузера для саб-агента `[SA-4] Browser` и модального вьюера (`AC-2 .. AC-8`).
@MainActor
public final class HardenedWebViewSessionController: NSObject, HardenedWebViewProviding, WKNavigationDelegate, WKUIDelegate {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let webView: WKWebView
    public let domBridge: IsolatedDOMSnapshotBridge
    public let downloadHandler: QuarantinedWebDownloadHandler

    private let artifactStore: any SessionArtifactStoring
    private let uploadStagingDirectoryURL: URL
    private let viewportSize: CGSize
    private var proxyEndpoint: SandboxEgressProxyEndpoint?
    private var activeHorizonMode: BrowserNetworkHorizonMode
    private var appliedPolicyHorizonMode: BrowserNetworkHorizonMode?
    private var inFlightContinuation: CheckedContinuation<Void, any Error>?
    private var isLoadingSyntheticHTML: Bool = false

    private var currentURLString: String?
    private var currentOriginString: String?
    private var visitedOriginsOrdered: [String] = []
    private var blockedOriginsOrdered: [String] = []
    private var latestScreenshotPath: String?
    private var quarantinedDownloadsOrdered: [String] = []
    private var detectedInjectionSignalsOrdered: [String] = []
    private var pendingHandoffState: BrowserHumanHandoffState?
    private var stagedUploadFileURLs: [URL] = []

    public private(set) var isInteractiveTakeoverEnabled: Bool = false
    public private(set) var lastDownloadError: BrowserSandboxError?
    public var onArtifactProduced: ((AgentArtifactItem) -> Void)?

    public var hostFacts: BrowserHostFactsSnapshot {
        BrowserHostFactsSnapshot(
            horizonMode: activeHorizonMode,
            currentURL: currentURLString,
            currentOrigin: currentOriginString,
            visitedOrigins: visitedOriginsOrdered,
            blockedOrigins: blockedOriginsOrdered,
            latestScreenshotArtifactPath: latestScreenshotPath,
            quarantinedDownloadPaths: quarantinedDownloadsOrdered,
            detectedInjectionSignals: detectedInjectionSignalsOrdered,
            pendingHandoff: pendingHandoffState
        )
    }

    public init(
        sessionID: UUID,
        actorTag: AgentActorTag = .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
        initialHorizonMode: BrowserNetworkHorizonMode = .externalWeb,
        proxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        domBridge: IsolatedDOMSnapshotBridge? = nil,
        viewportSize: CGSize = CGSize(width: SandboxTokens.browserDefaultViewportWidth, height: SandboxTokens.browserDefaultViewportHeight)
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.activeHorizonMode = initialHorizonMode
        self.proxyEndpoint = proxyEndpoint
        self.artifactStore = artifactStore
        self.domBridge = domBridge ?? IsolatedDOMSnapshotBridge()
        self.viewportSize = viewportSize
        self.uploadStagingDirectoryURL = SandboxTokens.browserUploadStagingDirectoryURL(sessionID: sessionID)

        // AC-2: 100% эфемерное хранилище без сохранения куки/кэша на диск и отключение авто-попапов.
        let configuration = WKWebViewConfiguration()
        let ephemeralStore = WKWebsiteDataStore.nonPersistent()
        BrowserSplitHorizonPolicy.applyProxyPolicy(mode: initialHorizonMode, proxyEndpoint: proxyEndpoint, to: ephemeralStore)
        configuration.websiteDataStore = ephemeralStore
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let createdWebView = WKWebView(frame: CGRect(origin: .zero, size: viewportSize), configuration: configuration)
        createdWebView.isInspectable = false
        self.webView = createdWebView

        var weakOwner: HardenedWebViewSessionController?
        self.downloadHandler = QuarantinedWebDownloadHandler(
            sessionID: sessionID,
            actorTag: actorTag,
            artifactStore: artifactStore,
            redirectValidator: { url in
                weakOwner?.validateAndRecordURLPolicy(url) ?? .failure(.navigationFailed("Browser session closed."))
            },
            onArtifactQuarantined: { item in weakOwner?.recordQuarantinedDownload(item) },
            onDownloadRejected: { error in weakOwner?.lastDownloadError = error }
        )

        super.init()
        weakOwner = self
        createdWebView.navigationDelegate = self
        createdWebView.uiDelegate = self
    }

    // MARK: - Управление сетевым горизонтом, прокси и режимом Interactive Takeover (AC-3, AC-7)

    public func updateProxyEndpoint(_ endpoint: SandboxEgressProxyEndpoint?) {
        self.proxyEndpoint = endpoint
        BrowserSplitHorizonPolicy.applyProxyPolicy(mode: activeHorizonMode, proxyEndpoint: endpoint, to: webView.configuration.websiteDataStore)
    }

    public func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws {
        activeHorizonMode = mode
        appliedPolicyHorizonMode = nil
        try await ensureHorizonPolicyApplied()
    }

    public func setInteractiveTakeoverEnabled(_ isEnabled: Bool) { isInteractiveTakeoverEnabled = isEnabled }

    public func clearPendingHandoff() {
        pendingHandoffState = nil
        isInteractiveTakeoverEnabled = false
    }

    // MARK: - Навигация, загрузка HTML, слепки DOM и действия [ref=N] (AC-2, AC-3, AC-4, AC-7)

    public func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode? = nil) async throws -> BrowserDOMSnapshot {
        if let horizonMode, horizonMode != activeHorizonMode {
            try await setHorizonMode(horizonMode)
        } else {
            try await ensureHorizonPolicyApplied()
        }

        let validatedURL = try validateAndRecordURLPolicy(url).get()
        try await performNavigationLoad { self.webView.load(URLRequest(url: validatedURL)) }

        let snapshot = try await captureDOMSnapshot()
        if let handoff = pendingHandoffState, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        return snapshot
    }

    public func loadHTMLString(_ html: String, baseURL: URL? = nil) async throws -> BrowserDOMSnapshot {
        try await ensureHorizonPolicyApplied()
        if let baseURL { _ = try validateAndRecordURLPolicy(baseURL).get() }
        isLoadingSyntheticHTML = true
        defer { isLoadingSyntheticHTML = false }
        try await performNavigationLoad { self.webView.loadHTMLString(html, baseURL: baseURL) }
        return try await captureDOMSnapshot()
    }

    public func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        let snapshot = try await domBridge.captureSnapshot(from: webView, horizonMode: activeHorizonMode)
        synchronizeHostFacts(with: snapshot)
        return snapshot
    }

    public func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        if let handoff = pendingHandoffState, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        let result = try await domBridge.performAction(request, in: webView)
        if let updatedSnapshot = try? await domBridge.captureSnapshot(from: webView, horizonMode: activeHorizonMode) {
            synchronizeHostFacts(with: updatedSnapshot)
        }
        return result
    }

    // MARK: - Карантин PNG-скриншотов и staging-файлов для runOpenPanelWith (AC-5)

    public func captureScreenshotToArtifacts(sessionID targetSessionID: UUID) async throws -> AgentArtifactItem {
        var temporaryOffscreenWindow: NSWindow?
        if webView.window == nil && webView.superview == nil {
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
            throw BrowserSandboxError.navigationFailed("Failed to capture WKWebView snapshot: \(error.localizedDescription)")
        }

        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            throw BrowserSandboxError.navigationFailed("Failed to encode WKWebView snapshot as PNG.")
        }

        let fileName = "\(SandboxTokens.browserScreenshotFilePrefix)\(UUID().uuidString.lowercased()).\(SandboxTokens.browserScreenshotFileExtension)"
        do {
            let stored = try artifactStore.storeGeneratedArtifact(
                fileName: fileName,
                kind: .image,
                data: pngData,
                sessionID: targetSessionID,
                actorTag: actorTag
            )
            if let path = stored.artifactFilePath { latestScreenshotPath = path }
            onArtifactProduced?(stored)
            return stored
        } catch {
            throw BrowserSandboxError.navigationFailed("Failed to store PNG screenshot in quarantine: \(error.localizedDescription)")
        }
    }

    @discardableResult
    public func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: uploadStagingDirectoryURL)
        var staged: [URL] = []

        for candidateURL in fileURLs {
            guard !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: candidateURL) else {
                throw BrowserSandboxError.navigationFailed("Protected or secret file blocked from upload staging: '\(candidateURL.lastPathComponent)'.")
            }
            var statBuf = Darwin.stat()
            guard Darwin.lstat(candidateURL.path, &statBuf) == 0, (statBuf.st_mode & S_IFMT) == S_IFREG else {
                throw BrowserSandboxError.navigationFailed("Upload staging accepts only regular non-symlink files.")
            }
            let fileBytes = Int64(max(0, statBuf.st_size))
            guard fileBytes <= SandboxTokens.maxBrowserDownloadBytes else {
                throw BrowserSandboxError.downloadExceedsSizeLimit(fileBytes)
            }

            let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(candidateURL.lastPathComponent)
            guard !sanitizedName.isEmpty else { continue }
            let data = try Data(contentsOf: candidateURL)
            let targetURL = uploadStagingDirectoryURL.appendingPathComponent("\(UUID().uuidString)-\(sanitizedName)", isDirectory: false)
            try data.write(to: targetURL, options: .atomic)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
            staged.append(targetURL)
        }

        stagedUploadFileURLs = staged
        return staged
    }

    /// Однократно выдаёт подготовленные staging-файлы для `<input type="file">` и очищает список без вызова Finder (`NSOpenPanel`).
    public func consumeStagedUploadFilesForOpenPanel(allowsMultipleSelection: Bool) -> [URL]? {
        guard !stagedUploadFileURLs.isEmpty else { return nil }
        let available = stagedUploadFileURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        stagedUploadFileURLs.removeAll()
        guard !available.isEmpty else { return nil }
        return allowsMultipleSelection ? available : [available[0]]
    }

    // MARK: - WKNavigationDelegate & WKUIDelegate

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let targetURL = navigationAction.request.url else { decisionHandler(.cancel); return }
        if isLoadingSyntheticHTML, targetURL.scheme?.lowercased() == "applewebdata" {
            decisionHandler(.allow)
            return
        }
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        switch validateAndRecordURLPolicy(targetURL) {
        case .success:
            decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow)
        case let .failure(policyError):
            if isMainFrame { completeInFlightNavigation(with: .failure(policyError)) }
            decisionHandler(.cancel)
        }
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
    ) {
        if let responseURL = navigationResponse.response.url {
            if case let .failure(policyError) = validateAndRecordURLPolicy(responseURL) {
                if navigationResponse.isForMainFrame { completeInFlightNavigation(with: .failure(policyError)) }
                decisionHandler(.cancel)
                return
            }
            if navigationResponse.isForMainFrame { recordVisitedURL(responseURL) }
        }
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = downloadHandler
        completeInFlightNavigation(with: .success(()))
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = downloadHandler
        completeInFlightNavigation(with: .success(()))
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let activeURL = webView.url { recordVisitedURL(activeURL) }
        completeInFlightNavigation(with: .success(()))
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        completeInFlightNavigation(with: .failure(BrowserSandboxError.navigationFailed(error.localizedDescription)))
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        completeInFlightNavigation(with: .failure(BrowserSandboxError.navigationFailed(error.localizedDescription)))
    }

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? { nil }

    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        completionHandler()
    }

    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        completionHandler(false)
    }

    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (String?) -> Void) {
        completionHandler(nil)
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor ([URL]?) -> Void) {
        completionHandler(consumeStagedUploadFilesForOpenPanel(allowsMultipleSelection: parameters.allowsMultipleSelection))
    }

    // MARK: - Приватные инварианты синхронизации <browser_host_facts> и ожиданий WKNavigation

    private func ensureHorizonPolicyApplied() async throws {
        guard appliedPolicyHorizonMode != activeHorizonMode else { return }
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        BrowserSplitHorizonPolicy.applyProxyPolicy(mode: activeHorizonMode, proxyEndpoint: proxyEndpoint, to: webView.configuration.websiteDataStore)
        let ruleList = try await BrowserSplitHorizonPolicy.compileContentRuleList(for: activeHorizonMode)
        controller.add(ruleList)
        appliedPolicyHorizonMode = activeHorizonMode
    }

    private func performNavigationLoad(_ triggerLoad: () -> WKNavigation?) async throws {
        completeInFlightNavigation(with: .failure(BrowserSandboxError.navigationFailed("Superseded by a newer browser navigation.")))
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            self.inFlightContinuation = continuation
            _ = triggerLoad()
        }
    }

    private func completeInFlightNavigation(with result: Result<Void, any Error>) {
        guard let continuation = inFlightContinuation else { return }
        inFlightContinuation = nil
        continuation.resume(with: result)
    }

    private func validateAndRecordURLPolicy(_ url: URL) -> Result<URL, BrowserSandboxError> {
        let validation = BrowserSplitHorizonPolicy.validateNavigationURL(url, horizonMode: activeHorizonMode)
        if case let .failure(error) = validation {
            switch error {
            case let .blockedHorizonOrigin(origin): appendUnique(origin, to: &blockedOriginsOrdered)
            case let .blockedScheme(scheme): appendUnique("\(scheme)://", to: &blockedOriginsOrdered)
            default: break
            }
        }
        return validation
    }

    private func recordVisitedURL(_ url: URL) {
        currentURLString = url.absoluteString
        currentOriginString = BrowserSplitHorizonPolicy.canonicalOrigin(for: url)
        if let origin = currentOriginString { appendUnique(origin, to: &visitedOriginsOrdered) }
    }

    private func recordQuarantinedDownload(_ item: AgentArtifactItem) {
        if let path = item.artifactFilePath { appendUnique(path, to: &quarantinedDownloadsOrdered) }
        onArtifactProduced?(item)
    }

    private func synchronizeHostFacts(with snapshot: BrowserDOMSnapshot) {
        if let parsedURL = URL(string: snapshot.url) {
            recordVisitedURL(parsedURL)
            pendingHandoffState = BrowserSplitHorizonPolicy.detectHumanHandoff(
                url: parsedURL,
                pageTitle: snapshot.title,
                visibleTextSnippet: snapshot.visibleTextExcerpt
            )
        }
        for signal in snapshot.detectedInjectionSignals {
            appendUnique(signal, to: &detectedInjectionSignalsOrdered)
        }
    }

    private func appendUnique(_ value: String, to array: inout [String]) {
        guard !value.isEmpty, !array.contains(value) else { return }
        array.append(value)
    }
}

// ABOUTME: EngineSandbox/BrowserSandbox/HardenedWebViewSessionController.swift
// ROLE: Эфемерный контроллер защищённого WKWebView с nonPersistent-хранилищем, Split-Horizon, PNG-скриншотами и реестром <browser_host_facts>.
// BOUNDARIES: Единственный файл EngineSandbox с локальным internal import AppKit для кодирования снимка PNG; запрещены SwiftUI и утечка NSImage в API.
// CONTEXT: Изолированный браузерный контур EngineSandbox с разделением сетевых горизонтов и защитой артефактов.

package import Domain
package import Foundation
package import WebKit
internal import AppKit
import Darwin

/// Расширение доменного контракта для хост-вьюера браузера без утечки `internal @preconcurrency import WebKit` в
/// `Domain`.
@MainActor
package protocol HardenedWebViewProviding: HardenedWebViewSessionControlling {
    var webView: WKWebView { get }
    var hostView: NSView { get }
}

@MainActor
package extension HardenedWebViewProviding {
    var hostView: NSView {
        webView
    }
}

/// Боевая реализация эфемерного контроллера браузера для саб-агента `[SA-4] Browser` и интерактивного takeover-окна.
@MainActor
package final class HardenedWebViewSessionController: NSObject, HardenedWebViewProviding {
    private enum SessionTokens {
        static let syntheticWebDataScheme = "applewebdata"
        static let schemeSuffix = "://"
        static let dotSeparator = "."
        static let sessionClosedMessage = "Browser session closed."
        static let snapshotCaptureFailurePrefix = "Failed to capture WKWebView snapshot: "
        static let pngEncodingFailureMessage = "Failed to encode WKWebView snapshot as PNG."
        static let screenshotStoreFailurePrefix = "Failed to store PNG screenshot in quarantine: "
        static let uploadProtectedBlockedPrefix = "Protected or secret file blocked from upload staging: '"
        static let uploadProtectedBlockedSuffix = "'."
        static let uploadNonRegularMessage = "Upload staging accepts only regular non-symlink files."
        static let stagingNameSeparator = "-"
        static let supersededNavigationMessage = "Superseded by a newer browser navigation."
    }

    package let actorTag: AgentActorTag
    package let webView: WKWebView
    package let domBridge: IsolatedDOMSnapshotBridge
    package let downloadHandler: QuarantinedWebDownloadHandler

    private let sessionID: UUID
    private let artifactStore: any SessionArtifactStoring
    private let uploadStagingDirectoryURL: URL
    private let viewportSize: CGSize
    private let domainAuthorizer: SandboxDomainAuthorizationHandler?
    private let securityPolicyProvider: (@MainActor () -> ProjectSecurityPolicy)?
    private let auditLogger: any SecurityAuditLogging?
    var proxyEndpoint: SandboxEgressProxyEndpoint?
    var activeHorizonMode: BrowserNetworkHorizonMode
    var appliedPolicyHorizonMode: BrowserNetworkHorizonMode?
    private var inFlightContinuation: CheckedContinuation<Void, any Error>?
    private var isLoadingSyntheticHTML: Bool = false

    var currentURLString: String?
    var currentOriginString: String?
    var visitedOriginsOrdered: [String] = []
    var blockedOriginsOrdered: [String] = []
    var latestScreenshotPath: String?
    var quarantinedDownloadsOrdered: [String] = []
    var detectedInjectionSignalsOrdered: [String] = []
    var pendingHandoffState: BrowserHumanHandoffState?
    private var stagedUploadFileURLs: [URL] = []

    var navigationStartInstant: ContinuousClock.Instant?
    var lastHTTPStatusCode: Int?
    var lastLoadDurationMs: Int?
    var kvoObservations: [NSKeyValueObservation] = []

    package private(set) var isInteractiveTakeoverEnabled: Bool = false
    package var pageTelemetry: BrowserPageTelemetrySnapshot = .init()
    package var activeViewportPreset: BrowserViewportPreset = .desktop
    package var onArtifactProduced: ((AgentArtifactItem) -> Void)?
    package var onTelemetryUpdated: ((BrowserPageTelemetrySnapshot) -> Void)?
    package var onHostFactsUpdated: ((BrowserHostFactsSnapshot) -> Void)?

    package var hostFacts: BrowserHostFactsSnapshot {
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

    package init(
        sessionID: UUID,
        actorTag: AgentActorTag = .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
        initialHorizonMode: BrowserNetworkHorizonMode = .externalWeb,
        proxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        domainAuthorizer: SandboxDomainAuthorizationHandler? = nil,
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        domBridge: IsolatedDOMSnapshotBridge? = nil,
        dlpScrubber: OutputDLPScrubber = OutputDLPScrubber(),
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared,
        securityPolicyProvider: (@MainActor () -> ProjectSecurityPolicy)? = nil,
        viewportSize: CGSize = CGSize(
            width: SandboxTokens.browserDefaultViewportWidth,
            height: SandboxTokens.browserDefaultViewportHeight
        )
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.activeHorizonMode = initialHorizonMode
        self.proxyEndpoint = proxyEndpoint
        self.domainAuthorizer = domainAuthorizer
        self.securityPolicyProvider = securityPolicyProvider
        self.auditLogger = auditLogger
        self.artifactStore = artifactStore
        self.domBridge = domBridge ?? IsolatedDOMSnapshotBridge(dlpScrubber: dlpScrubber, auditLogger: auditLogger)
        self.viewportSize = viewportSize
        self.uploadStagingDirectoryURL = SandboxTokens.browserUploadStagingDirectoryURL(sessionID: sessionID)

        let configuration = WKWebViewConfiguration()
        let ephemeralStore = WKWebsiteDataStore.nonPersistent()
        BrowserSplitHorizonPolicy.applyProxyPolicy(
            mode: initialHorizonMode,
            proxyEndpoint: proxyEndpoint,
            to: ephemeralStore
        )
        configuration.websiteDataStore = ephemeralStore
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.preferences.isElementFullscreenEnabled = false
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let createdWebView = WKWebView(frame: CGRect(origin: .zero, size: viewportSize), configuration: configuration)
        createdWebView.isInspectable = false
        self.webView = createdWebView

        weak var weakOwner: HardenedWebViewSessionController?
        self.downloadHandler = QuarantinedWebDownloadHandler(
            sessionID: sessionID,
            actorTag: actorTag,
            downloadPolicy: securityPolicyProvider?().browserDownloadPolicy ?? .quarantineWithApproval,
            artifactStore: artifactStore,
            auditLogger: auditLogger,
            redirectValidator: { url in
                weakOwner?
                    .validateAndRecordURLPolicy(url) ?? .failure(.navigationFailed(SessionTokens.sessionClosedMessage))
            },
            onArtifactQuarantined: { item in weakOwner?.recordQuarantinedDownload(item) }
        )

        super.init()
        weakOwner = self
        createdWebView.navigationDelegate = self
        createdWebView.uiDelegate = self
        installTelemetryObservers()
    }

    isolated deinit {
        kvoObservations.forEach { $0.invalidate() }
    }

    // MARK: - Управление сетевым горизонтом, прокси и режимом Interactive Takeover

    package func updateProxyEndpoint(_ endpoint: SandboxEgressProxyEndpoint?) {
        self.proxyEndpoint = endpoint
        BrowserSplitHorizonPolicy.applyProxyPolicy(
            mode: activeHorizonMode,
            proxyEndpoint: endpoint,
            to: webView.configuration.websiteDataStore
        )
    }

    package func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws {
        activeHorizonMode = mode
        appliedPolicyHorizonMode = nil
        try await ensureHorizonPolicyApplied()
    }

    package func setInteractiveTakeoverEnabled(_ isEnabled: Bool) {
        isInteractiveTakeoverEnabled = isEnabled
    }

    // MARK: - Навигация, загрузка HTML, слепки DOM и действия [ref=N]

    package func navigate(to url: URL,
                          horizonMode: BrowserNetworkHorizonMode? = nil) async throws -> BrowserDOMSnapshot {
        if let horizonMode, horizonMode != activeHorizonMode {
            try await setHorizonMode(horizonMode)
        } else {
            try await ensureHorizonPolicyApplied()
        }

        let validatedURL = try validateAndRecordURLPolicy(url).get()
        if activeHorizonMode == .externalWeb,
           proxyEndpoint != nil,
           let domainAuthorizer,
           let host = validatedURL.host,
           !host.isEmpty {
            let scheme = (validatedURL.scheme ?? "").lowercased()
            let defaultPort: UInt16 = (scheme == SandboxTokens.browserSchemeHTTPS)
                ? SandboxTokens.browserDefaultHTTPSPort
                : SandboxTokens.browserDefaultHTTPPort
            let resolvedPort = validatedURL.port.flatMap { UInt16(exactly: $0) } ?? defaultPort
            let isAuthorized = await domainAuthorizer(host, resolvedPort)
            if !isAuthorized {
                let originLabel = BrowserSplitHorizonPolicy.canonicalOrigin(for: validatedURL) ?? validatedURL
                    .absoluteString
                appendUnique(originLabel, to: &blockedOriginsOrdered)
                throw BrowserSandboxError.blockedHorizonOrigin(originLabel)
            }
        }
        try await performNavigationLoad { self.webView.load(URLRequest(url: validatedURL)) }

        let snapshot = try await captureDOMSnapshot()
        if let handoff = pendingHandoffState, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        return snapshot
    }

    package func loadHTMLString(_ html: String, baseURL: URL? = nil) async throws -> BrowserDOMSnapshot {
        try await ensureHorizonPolicyApplied()
        if let baseURL {
            _ = try validateAndRecordURLPolicy(baseURL).get()
        }
        isLoadingSyntheticHTML = true
        defer { isLoadingSyntheticHTML = false }
        try await performNavigationLoad { self.webView.loadHTMLString(html, baseURL: baseURL) }
        return try await captureDOMSnapshot()
    }

    package func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        let snapshot = try await domBridge.captureSnapshot(from: webView, horizonMode: activeHorizonMode)
        synchronizeHostFacts(with: snapshot)
        return snapshot
    }

    package func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        if let handoff = pendingHandoffState, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        let result = try await domBridge.performAction(request, in: webView)
        if let updatedSnapshot = try? await domBridge.captureSnapshot(from: webView, horizonMode: activeHorizonMode) {
            synchronizeHostFacts(with: updatedSnapshot)
        }
        return result
    }

    // MARK: - Карантин PNG-скриншотов и staging-файлов для runOpenPanelWith

    package func captureScreenshotToArtifacts(sessionID targetSessionID: UUID) async throws -> AgentArtifactItem {
        var temporaryOffscreenWindow: NSWindow?
        // Чтение unowned-свойства NSView.window безопасно на @MainActor при живом экземпляре WKWebView.
        if (unsafe webView.window) == nil && (unsafe webView.superview) == nil {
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

        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            throw BrowserSandboxError.navigationFailed(SessionTokens.pngEncodingFailureMessage)
        }

        let fileName = "\(SandboxTokens.browserScreenshotFilePrefix)\(UUID().uuidString.lowercased())\(SessionTokens.dotSeparator)\(SandboxTokens.browserScreenshotFileExtension)"
        do {
            let stored = try artifactStore.storeGeneratedArtifact(
                fileName: fileName, kind: .image, data: pngData, sessionID: targetSessionID, actorTag: actorTag
            )
            if let path = stored.artifactFilePath {
                latestScreenshotPath = path
            }
            onArtifactProduced?(stored)
            return stored
        } catch {
            throw BrowserSandboxError
                .navigationFailed("\(SessionTokens.screenshotStoreFailurePrefix)\(error.localizedDescription)")
        }
    }

    @discardableResult
    package func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: uploadStagingDirectoryURL)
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
            let targetURL = uploadStagingDirectoryURL.appendingPathComponent(
                "\(UUID().uuidString)\(SessionTokens.stagingNameSeparator)\(sanitizedName)", isDirectory: false
            )
            try data.write(to: targetURL, options: .atomic)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
            staged.append(targetURL)
        }

        stagedUploadFileURLs = staged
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

    // MARK: - Внутренняя синхронизация <browser_host_facts> и навигации

    private func ensureHorizonPolicyApplied() async throws {
        guard appliedPolicyHorizonMode != activeHorizonMode else { return }
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        BrowserSplitHorizonPolicy.applyProxyPolicy(
            mode: activeHorizonMode,
            proxyEndpoint: proxyEndpoint,
            to: webView.configuration.websiteDataStore
        )
        let ruleList = try await BrowserSplitHorizonPolicy.compileContentRuleList(for: activeHorizonMode)
        controller.add(ruleList)
        appliedPolicyHorizonMode = activeHorizonMode
    }

    private func performNavigationLoad(_ triggerLoad: () -> WKNavigation?) async throws {
        completeInFlightNavigation(with: .failure(BrowserSandboxError
                .navigationFailed(SessionTokens.supersededNavigationMessage)))
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            self.inFlightContinuation = continuation
            _ = triggerLoad()
        }
    }

    func completeInFlightNavigation(with result: Result<Void, any Error>) {
        guard let continuation = inFlightContinuation else { return }
        inFlightContinuation = nil
        continuation.resume(with: result)
    }

    func validateAndRecordURLPolicy(_ url: URL) -> Result<URL, BrowserSandboxError> {
        let policy = securityPolicyProvider?() ?? .defaultValue
        let validation = BrowserSplitHorizonPolicy.validateNavigationURL(
            url,
            horizonMode: activeHorizonMode,
            securityPolicy: policy
        )
        if case let .failure(error) = validation {
            switch error {
            case let .blockedHorizonOrigin(origin): appendUnique(origin, to: &blockedOriginsOrdered)
            case let .blockedScheme(scheme): appendUnique(
                    "\(scheme)\(SessionTokens.schemeSuffix)",
                    to: &blockedOriginsOrdered
                )
            default: break
            }
            if let auditLogger {
                let targetSessionID = sessionID
                let targetString = url.absoluteString
                let summary = error.localizedDescription
                Task {
                    await auditLogger.record(
                        SecurityAuditEvent(
                            sessionID: targetSessionID,
                            kind: .browserPolicyBlocked,
                            summary: summary,
                            target: targetString,
                            tier: nil
                        )
                    )
                }
            }
        }
        return validation
    }

    func recordVisitedURL(_ url: URL) {
        currentURLString = url.absoluteString
        currentOriginString = BrowserSplitHorizonPolicy.canonicalOrigin(for: url)
        if let origin = currentOriginString {
            appendUnique(origin, to: &visitedOriginsOrdered)
        }
        onHostFactsUpdated?(hostFacts)
    }

    private func recordQuarantinedDownload(_ item: AgentArtifactItem) {
        if let path = item.artifactFilePath {
            appendUnique(path, to: &quarantinedDownloadsOrdered)
        }
        onArtifactProduced?(item)
    }

    private func synchronizeHostFacts(with snapshot: BrowserDOMSnapshot) {
        if let parsedURL = URL(string: snapshot.url) {
            recordVisitedURL(parsedURL)
            pendingHandoffState = BrowserSplitHorizonPolicy.detectHumanHandoff(
                url: parsedURL, pageTitle: snapshot.title, visibleTextSnippet: snapshot.visibleTextExcerpt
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

    var isSyntheticHTMLLoadActive: Bool {
        isLoadingSyntheticHTML
    }

    static var syntheticWebDataSchemeToken: String {
        SessionTokens.syntheticWebDataScheme
    }
}

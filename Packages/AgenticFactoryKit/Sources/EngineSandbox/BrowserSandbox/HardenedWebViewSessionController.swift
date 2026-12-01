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
    enum SessionTokens {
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

    let sessionID: UUID
    let artifactStore: any SessionArtifactStoring
    let uploadStagingDirectoryURL: URL
    let viewportSize: CGSize
    private let domainAuthorizer: SandboxDomainAuthorizationHandler?
    private let securityPolicyProvider: (@MainActor () -> ProjectSecurityPolicy)?
    let auditLogger: any SecurityAuditLogging?
    var proxyEndpoint: SandboxEgressProxyEndpoint?
    var activeHorizonMode: BrowserNetworkHorizonMode
    var appliedPolicyHorizonMode: BrowserNetworkHorizonMode?
    var inFlightContinuation: CheckedContinuation<Void, any Error>?
    var inFlightNavigationID: UUID?
    var isInvalidated: Bool = false
    private var isLoadingSyntheticHTML: Bool = false

    var currentURLString: String?
    var currentOriginString: String?
    var visitedOriginsOrdered: [String] = []
    var blockedOriginsOrdered: [String] = []
    var latestScreenshotPath: String?
    var quarantinedDownloadsOrdered: [String] = []
    var detectedInjectionSignalsOrdered: [String] = []
    var pendingHandoffState: BrowserHumanHandoffState?
    var stagedUploadFileURLs: [URL] = []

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
        artifactStore: any SessionArtifactStoring = SessionArtifactStore.ephemeralFallback(),
        domBridge: IsolatedDOMSnapshotBridge? = nil,
        dlpScrubber: OutputDLPScrubber = OutputDLPScrubber(),
        auditLogger: any SecurityAuditLogging? = nil,
        securityPolicyProvider: (@MainActor () -> ProjectSecurityPolicy)? = nil,
        downloadApprovalHandler: QuarantinedWebDownloadHandler.DownloadApprovalHandler? = nil,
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
        self.uploadStagingDirectoryURL = SandboxTokens.browserUploadStagingDirectoryURL(
            sessionID: sessionID,
            sessionsRootURL: artifactStore.sessionsRootURL
        )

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
            downloadPolicyProvider: {
                securityPolicyProvider?().browserDownloadPolicy ?? .quarantineWithApproval
            },
            downloadApprovalHandler: downloadApprovalHandler,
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
        performSynchronousTeardown()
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
        if mode != activeHorizonMode {
            await resetEphemeralData()
        }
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
           validatedURL.absoluteString.lowercased() != SandboxTokens.browserAboutBlankURLString {
            guard proxyEndpoint != nil else {
                let originLabel = BrowserSplitHorizonPolicy.canonicalOrigin(for: validatedURL)
                    ?? validatedURL.absoluteString
                appendUnique(originLabel, to: &blockedOriginsOrdered)
                recordPolicyBlockedAudit(
                    targetURL: validatedURL,
                    summary: "External web navigation blocked fail-closed: proxy endpoint is unavailable."
                )
                throw BrowserSandboxError.blockedHorizonOrigin(originLabel)
            }
            if let domainAuthorizer,
               let host = validatedURL.host,
               !host.isEmpty {
                let scheme = (validatedURL.scheme ?? "").lowercased()
                let defaultPort: UInt16 = (scheme == SandboxTokens.browserSchemeHTTPS)
                    ? SandboxTokens.browserDefaultHTTPSPort
                    : SandboxTokens.browserDefaultHTTPPort
                let resolvedPort = validatedURL.port.flatMap { UInt16(exactly: $0) } ?? defaultPort
                let isAuthorized = await domainAuthorizer(host, resolvedPort)
                if !isAuthorized {
                    let originLabel = BrowserSplitHorizonPolicy.canonicalOrigin(for: validatedURL)
                        ?? validatedURL.absoluteString
                    appendUnique(originLabel, to: &blockedOriginsOrdered)
                    throw BrowserSandboxError.blockedHorizonOrigin(originLabel)
                }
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

    // MARK: - Внутренняя синхронизация <browser_host_facts> и политики URL

    func ensureHorizonPolicyApplied() async throws {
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
            recordPolicyBlockedAudit(targetURL: url, summary: error.localizedDescription)
        }
        return validation
    }

    func recordPolicyBlockedAudit(targetURL: URL, summary: String) {
        guard let auditLogger else { return }
        let targetSessionID = sessionID
        let targetString = targetURL.absoluteString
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

    func appendUnique(_ value: String, to array: inout [String]) {
        guard !value.isEmpty, !array.contains(value) else { return }
        if array.count >= SandboxTokens.maxBrowserTelemetryEntries {
            array.removeFirst(array.count - SandboxTokens.maxBrowserTelemetryEntries + 1)
        }
        array.append(value)
    }

    var isSyntheticHTMLLoadActive: Bool {
        isLoadingSyntheticHTML
    }

    static var syntheticWebDataSchemeToken: String {
        SessionTokens.syntheticWebDataScheme
    }
}

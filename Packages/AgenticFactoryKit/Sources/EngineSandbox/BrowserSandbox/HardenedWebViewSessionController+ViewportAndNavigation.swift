// ABOUTME: EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+ViewportAndNavigation.swift
// ROLE: Ручная навигация пользователя с авто-определением и очисткой Split-Horizon, управление историей, viewport-пресетами и сбросом эфемерных данных.
// BOUNDARIES: Запрещён обход BrowserSplitHorizonPolicy и domainAuthorizer; обязателен сброс WKWebsiteDataStore при смене горизонта.
// CONTEXT: Предоставляет команды навигации и переключения viewport для HardenedWebViewSessionController и панели встроенного браузера.

package import Domain
package import Foundation
import WebKit

package extension HardenedWebViewSessionController {
    // MARK: - Ручная навигация и управление сессией из XL-окна

    func navigateByUser(to url: URL) async throws {
        guard let scheme = url.scheme?.lowercased(),
              BrowserURLPolicyTokens.allowedNetworkSchemes.contains(scheme) else {
            throw BrowserSandboxError.blockedScheme(url.scheme ?? url.absoluteString)
        }

        let targetHorizon = Self.resolvedHorizonMode(for: url)
        if targetHorizon != activeHorizonMode {
            try await setHorizonMode(targetHorizon)
        }
        _ = try await navigate(to: url, horizonMode: nil)
    }

    func goBack() {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward() {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func reloadOrStop() {
        if webView.isLoading {
            webView.stopLoading()
        } else {
            webView.reload()
        }
    }

    func setViewportPreset(_ preset: BrowserViewportPreset) {
        activeViewportPreset = preset
        switch preset {
        case .desktop:
            webView.customUserAgent = nil
        case .tablet:
            webView.customUserAgent = SandboxTokens.browserTabletUserAgent
        case .mobile:
            webView.customUserAgent = SandboxTokens.browserMobileUserAgent
        }

        if let currentURL = webView.url,
           currentURL.absoluteString != SandboxTokens.browserAboutBlankURLString {
            webView.reload()
        }
    }

    func resetEphemeralData() async {
        webView.stopLoading()
        let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        await webView.configuration.websiteDataStore.removeData(ofTypes: dataTypes, modifiedSince: .distantPast)

        currentURLString = nil
        currentOriginString = nil
        visitedOriginsOrdered.removeAll()
        blockedOriginsOrdered.removeAll()
        detectedInjectionSignalsOrdered.removeAll()
        pendingHandoffState = nil
        lastHTTPStatusCode = nil
        lastLoadDurationMs = nil
        navigationStartInstant = nil

        if let blankURL = URL(string: SandboxTokens.browserAboutBlankURLString) {
            webView.load(URLRequest(url: blankURL))
        }
        publishTelemetrySnapshot()
        onHostFactsUpdated?(hostFacts)
    }

    func resumeFromHandoff() {
        pendingHandoffState = nil
        setInteractiveTakeoverEnabled(false)
        onHostFactsUpdated?(hostFacts)
    }

    private static func resolvedHorizonMode(for url: URL) -> BrowserNetworkHorizonMode {
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased()
        if scheme == SandboxTokens.browserSchemeHTTP,
           host == SandboxTokens.browserLocalhostName || host == SandboxTokens.browserLoopbackIPv4Address {
            let resolvedPort = url.port.flatMap(UInt16.init(exactly:)) ?? SandboxTokens.browserDefaultHTTPPort
            return .localDevPreview(port: resolvedPort)
        }
        return .externalWeb
    }
}

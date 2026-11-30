// ABOUTME: EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Telemetry.swift
// ROLE: KVO-наблюдение за нативной телеметрией WKWebView (прогресс, TLS, навигация) и замер времени загрузки страниц.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI и прямая модификация сетевых политик Split-Horizon.
// CONTEXT: Обновляет BrowserPageTelemetrySnapshot для HardenedWebViewSessionController и подписчиков BrowserSessionRegistry.

import Domain
import Foundation
import WebKit

extension HardenedWebViewSessionController {
    // MARK: - KVO-подписки и публикация телеметрии

    func installTelemetryObservers() {
        let schedulePublish: @Sendable (WKWebView, Any) -> Void = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.publishTelemetrySnapshot()
            }
        }

        kvoObservations = [
            webView.observe(\.estimatedProgress, options: [.new], changeHandler: schedulePublish),
            webView.observe(\.isLoading, options: [.new], changeHandler: schedulePublish),
            webView.observe(\.canGoBack, options: [.new], changeHandler: schedulePublish),
            webView.observe(\.canGoForward, options: [.new], changeHandler: schedulePublish),
            webView.observe(\.title, options: [.new], changeHandler: schedulePublish),
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.handleObservedURLChange()
                }
            },
            webView.observe(\.hasOnlySecureContent, options: [.new], changeHandler: schedulePublish)
        ]
    }

    private func handleObservedURLChange() {
        if currentURLString != nil,
           !webView.isLoading,
           let observedURL = webView.url,
           observedURL.absoluteString != SandboxTokens.browserAboutBlankURLString,
           observedURL.absoluteString != currentURLString {
            recordVisitedURL(observedURL)
        }
        publishTelemetrySnapshot()
    }

    func markNavigationStarted() {
        navigationStartInstant = ContinuousClock.now
        lastHTTPStatusCode = nil
        publishTelemetrySnapshot()
    }

    func markNavigationFinished() {
        if let start = navigationStartInstant {
            let elapsed = ContinuousClock.now - start
            let secondsMs = elapsed.components.seconds * SandboxTokens.browserMillisecondsPerSecond
            let attoMs = elapsed.components.attoseconds / SandboxTokens.browserAttosecondsPerMillisecond
            lastLoadDurationMs = max(0, Int(secondsMs + attoMs))
            navigationStartInstant = nil
        }
        publishTelemetrySnapshot()
    }

    func recordHTTPStatusCode(_ statusCode: Int) {
        lastHTTPStatusCode = statusCode
        publishTelemetrySnapshot()
    }

    func publishTelemetrySnapshot() {
        let snapshot = BrowserPageTelemetrySnapshot(
            pageTitle: webView.title,
            isLoading: webView.isLoading,
            estimatedProgress: webView.estimatedProgress,
            canGoBack: webView.canGoBack,
            canGoForward: webView.canGoForward,
            hasOnlySecureContent: webView.hasOnlySecureContent,
            lastHTTPStatusCode: lastHTTPStatusCode,
            lastLoadDurationMs: lastLoadDurationMs
        )
        guard snapshot != pageTelemetry else { return }
        pageTelemetry = snapshot
        onTelemetryUpdated?(snapshot)
    }
}

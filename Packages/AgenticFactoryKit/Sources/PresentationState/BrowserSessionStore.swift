// ABOUTME: PresentationState/BrowserSessionStore.swift
// ROLE: Реактивный @Observable стор живого браузера песочницы: навигация, история, viewport-пресеты, скриншоты, внешний браузер и handoff.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/WebKit/Engine*; все эффекты проходят строго через BrowserSessionActionPort.
// CONTEXT: Предоставляет реактивное состояние для FeatureDiagnostics/Browser, координируя интерактивное управление браузером агента.

package import Domain
package import Foundation
import Observation

/// Токены конфигурации живого браузера без магических констант.
private enum BrowserSessionStoreTokens {
    static let screenshotFeedbackDurationSeconds: UInt64 = 2
}

/// Гексагональный порт управления встроенным браузером песочницы и ручным перехватом (takeover/handoff).
package struct BrowserSessionActionPort {
    package var setBrowserInteractiveTakeover: @MainActor (
        _ sessionID: UUID,
        _ isActive: Bool
    ) async throws -> BrowserHostFactsSnapshot?
    package var closeBrowserSession: @MainActor (_ sessionID: UUID) async throws -> Void
    package var navigateBrowser: @MainActor (_ sessionID: UUID, _ url: URL) async throws -> BrowserHostFactsSnapshot?
    package var browserGoBack: @MainActor (_ sessionID: UUID) async -> Void
    package var browserGoForward: @MainActor (_ sessionID: UUID) async -> Void
    package var browserReloadOrStop: @MainActor (_ sessionID: UUID) async -> Void
    package var setBrowserViewportPreset: @MainActor (_ sessionID: UUID, _ preset: BrowserViewportPreset) async -> Void
    package var captureBrowserScreenshot: @MainActor (_ sessionID: UUID) async throws -> AgentArtifactItem?
    package var openBrowserInDefaultBrowser: @MainActor (_ url: URL) async -> Void
    package var resetBrowserEphemeralSession: @MainActor (_ sessionID: UUID) async -> BrowserHostFactsSnapshot?
    package var resumeBrowserFromHandoff: @MainActor (_ sessionID: UUID) async throws -> BrowserHostFactsSnapshot?

    package init(
        setBrowserInteractiveTakeover: @escaping @MainActor (
            _ sessionID: UUID,
            _ isActive: Bool
        ) async throws -> BrowserHostFactsSnapshot? = { _, _ in nil },
        closeBrowserSession: @escaping @MainActor (_ sessionID: UUID) async throws -> Void = { _ in },
        navigateBrowser: @escaping @MainActor (
            _ sessionID: UUID,
            _ url: URL
        ) async throws -> BrowserHostFactsSnapshot? = { _, _ in nil },
        browserGoBack: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        browserGoForward: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        browserReloadOrStop: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        setBrowserViewportPreset: @escaping @MainActor (
            _ sessionID: UUID,
            _ preset: BrowserViewportPreset
        ) async -> Void = { _, _ in },
        captureBrowserScreenshot: @escaping @MainActor (
            _ sessionID: UUID
        ) async throws -> AgentArtifactItem? = { _ in nil },
        openBrowserInDefaultBrowser: @escaping @MainActor (_ url: URL) async -> Void = { _ in },
        resetBrowserEphemeralSession: @escaping @MainActor (
            _ sessionID: UUID
        ) async -> BrowserHostFactsSnapshot? = { _ in nil },
        resumeBrowserFromHandoff: @escaping @MainActor (
            _ sessionID: UUID
        ) async throws -> BrowserHostFactsSnapshot? = { _ in nil }
    ) {
        self.setBrowserInteractiveTakeover = setBrowserInteractiveTakeover
        self.closeBrowserSession = closeBrowserSession
        self.navigateBrowser = navigateBrowser
        self.browserGoBack = browserGoBack
        self.browserGoForward = browserGoForward
        self.browserReloadOrStop = browserReloadOrStop
        self.setBrowserViewportPreset = setBrowserViewportPreset
        self.captureBrowserScreenshot = captureBrowserScreenshot
        self.openBrowserInDefaultBrowser = openBrowserInDefaultBrowser
        self.resetBrowserEphemeralSession = resetBrowserEphemeralSession
        self.resumeBrowserFromHandoff = resumeBrowserFromHandoff
    }

    package static let noop = Self()

    package static let previewMock = Self(
        setBrowserInteractiveTakeover: { _, _ in PresentationPreviewSeeds.sampleBrowserHostFacts }
    )
}

/// Реактивный стор состояния и команд встроенного браузера песочницы для активной сессии.
@Observable
package final class BrowserSessionStore: SessionScopedStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var browserHostFacts: BrowserHostFactsSnapshot?
    package private(set) var isBrowserTakeoverActive: Bool
    package private(set) var browserPageTelemetry: BrowserPageTelemetrySnapshot = .init()
    package private(set) var browserViewportPreset: BrowserViewportPreset = .desktop
    package private(set) var browserScreenshotSavedBannerVisible: Bool = false
    package private(set) var lastErrorMessage: String?

    package var browserInteractionMode: BrowserInteractionMode {
        isBrowserTakeoverActive ? .takeover : .observe
    }

    package var canOpenCurrentURLInDefaultBrowser: Bool {
        resolvedExternalOpenURL != nil
    }

    package var resolvedExternalOpenURL: URL? {
        guard let rawURL = browserHostFacts?.currentURL,
              let url = URL(string: rawURL),
              let scheme = url.scheme?.lowercased(),
              BrowserURLPolicyTokens.allowedNetworkSchemes.contains(scheme),
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Хук уведомления `DiagnosticsStore` о новом артефакте скриншота.
    @ObservationIgnored package var onScreenshotArtifactCaptured: ((AgentArtifactItem) -> Void)?
    @ObservationIgnored private let port: BrowserSessionActionPort
    @ObservationIgnored private let formatError: PresentationErrorFormatter
    @ObservationIgnored private var screenshotFeedbackTask: Task<Void, Never>?

    package init(
        activeSessionID: UUID? = nil,
        browserHostFacts: BrowserHostFactsSnapshot? = nil,
        isBrowserTakeoverActive: Bool = false,
        port: BrowserSessionActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.browserHostFacts = browserHostFacts
        self.isBrowserTakeoverActive = isBrowserTakeoverActive
        self.port = port
        self.formatError = formatError
    }

    // MARK: - Синхронизация фактов и телеметрии

    package func activateSession(_ sessionID: UUID?, hostFacts: BrowserHostFactsSnapshot? = nil) {
        if activeSessionID != sessionID {
            resetTransientState()
        }
        activeSessionID = sessionID
        browserHostFacts = hostFacts
        lastErrorMessage = nil
    }

    package func applyBrowserHostFacts(_ facts: BrowserHostFactsSnapshot?) {
        browserHostFacts = facts
    }

    package func applyBrowserPageTelemetry(_ snapshot: BrowserPageTelemetrySnapshot) {
        browserPageTelemetry = snapshot
    }

    package func clearActiveSession() {
        activeSessionID = nil
        browserHostFacts = nil
        lastErrorMessage = nil
        resetTransientState()
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    private func resetTransientState() {
        screenshotFeedbackTask?.cancel()
        screenshotFeedbackTask = nil
        isBrowserTakeoverActive = false
        browserPageTelemetry = BrowserPageTelemetrySnapshot()
        browserViewportPreset = .desktop
        browserScreenshotSavedBannerVisible = false
    }

    // MARK: - Режимы, навигация, скриншоты и handoff

    package func setBrowserInteractionMode(_ mode: BrowserInteractionMode) async {
        await setBrowserInteractiveTakeover(mode == .takeover)
    }

    package func setBrowserInteractiveTakeover(_ isActive: Bool) async {
        guard let capturedSessionID = activeSessionID else {
            isBrowserTakeoverActive = isActive
            return
        }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.setBrowserInteractiveTakeover(capturedSessionID, isActive) },
            onSuccess: { updatedFacts in
                self.isBrowserTakeoverActive = isActive
                if let updatedFacts {
                    self.browserHostFacts = updatedFacts
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func setBrowserViewportPreset(_ preset: BrowserViewportPreset) async {
        browserViewportPreset = preset
        guard let activeSessionID else { return }
        await port.setBrowserViewportPreset(activeSessionID, preset)
    }

    package func closeBrowserSession() async {
        guard let capturedSessionID = activeSessionID else {
            browserHostFacts = nil
            resetTransientState()
            return
        }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.closeBrowserSession(capturedSessionID) },
            onSuccess: { _ in
                self.browserHostFacts = nil
                self.resetTransientState()
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func navigateBrowser(urlString: String) async {
        guard let capturedSessionID = activeSessionID else { return }
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let parsedURL = Self.normalizedExternalOrLocalURL(from: trimmed) else {
            lastErrorMessage = formatError(BrowserSandboxError.blockedScheme(trimmed))
            return
        }

        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.navigateBrowser(capturedSessionID, parsedURL) },
            onSuccess: { updatedFacts in
                if let updatedFacts {
                    self.browserHostFacts = updatedFacts
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func browserGoBack() async {
        guard let activeSessionID else { return }
        await port.browserGoBack(activeSessionID)
    }

    package func browserGoForward() async {
        guard let activeSessionID else { return }
        await port.browserGoForward(activeSessionID)
    }

    package func browserReloadOrStop() async {
        guard let activeSessionID else { return }
        await port.browserReloadOrStop(activeSessionID)
    }

    package func captureBrowserScreenshot() async {
        guard let capturedSessionID = activeSessionID else { return }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.captureBrowserScreenshot(capturedSessionID) },
            onSuccess: { artifact in
                if let artifact {
                    self.onScreenshotArtifactCaptured?(artifact)
                    self.showScreenshotSavedFeedback()
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func openCurrentURLInDefaultBrowser() async {
        guard let url = resolvedExternalOpenURL else { return }
        await port.openBrowserInDefaultBrowser(url)
    }

    package func resetBrowserEphemeralSession() async {
        guard let capturedSessionID = activeSessionID else {
            browserHostFacts = nil
            browserPageTelemetry = BrowserPageTelemetrySnapshot()
            isBrowserTakeoverActive = false
            return
        }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { await self.port.resetBrowserEphemeralSession(capturedSessionID) },
            onSuccess: { updatedFacts in
                self.browserHostFacts = updatedFacts
                self.browserPageTelemetry = BrowserPageTelemetrySnapshot()
                self.isBrowserTakeoverActive = false
            }
        )
    }

    package func resumeBrowserFromHandoff() async {
        guard let capturedSessionID = activeSessionID else { return }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.resumeBrowserFromHandoff(capturedSessionID) },
            onSuccess: { updatedFacts in
                self.isBrowserTakeoverActive = false
                if let updatedFacts {
                    self.browserHostFacts = updatedFacts
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    private func showScreenshotSavedFeedback() {
        screenshotFeedbackTask?.cancel()
        browserScreenshotSavedBannerVisible = true
        screenshotFeedbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(BrowserSessionStoreTokens.screenshotFeedbackDurationSeconds))
            guard !Task.isCancelled else { return }
            self?.browserScreenshotSavedBannerVisible = false
        }
    }

    package static func normalizedExternalOrLocalURL(from rawInput: String) -> URL? {
        let lowercased = rawInput.lowercased()
        if lowercased.contains(BrowserURLPolicyTokens.schemeSeparator) {
            guard let parsed = URL(string: rawInput),
                  let scheme = parsed.scheme?.lowercased(),
                  BrowserURLPolicyTokens.allowedNetworkSchemes.contains(scheme),
                  let host = parsed.host,
                  !host.isEmpty else {
                return nil
            }
            return parsed
        }

        if let colonIndex = lowercased.firstIndex(of: BrowserURLPolicyTokens.colonCharacter) {
            let prefix = String(lowercased[..<colonIndex])
            let isHostPortPrefix = prefix == BrowserURLPolicyTokens.localhostName
                || prefix == BrowserURLPolicyTokens.loopbackIPv4Address
            if !isHostPortPrefix {
                return nil
            }
        }

        let isLocalhost = lowercased.hasPrefix(BrowserURLPolicyTokens.localhostName)
            || lowercased.hasPrefix(BrowserURLPolicyTokens.loopbackIPv4Address)
        let schemePrefix = isLocalhost
            ? BrowserURLPolicyTokens.httpSchemePrefix
            : BrowserURLPolicyTokens.httpsSchemePrefix
        guard let parsed = URL(string: "\(schemePrefix)\(rawInput)"),
              let host = parsed.host,
              !host.isEmpty else {
            return nil
        }
        return parsed
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> BrowserSessionStore {
        BrowserSessionStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            browserHostFacts: PresentationPreviewSeeds.sampleBrowserHostFacts,
            isBrowserTakeoverActive: false,
            port: .previewMock
        )
    }
}

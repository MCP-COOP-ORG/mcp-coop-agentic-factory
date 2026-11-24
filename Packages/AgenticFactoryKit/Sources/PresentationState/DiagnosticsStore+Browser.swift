// ABOUTME: PresentationState/DiagnosticsStore+Browser.swift
// ROLE: Расширение DiagnosticsStore для управления живым браузером: навигация, телеметрия, viewport-пресеты, скриншоты, внешний браузер и handoff.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/WebKit/Engine*; все эффекты проходят строго через DiagnosticsActionPort.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation

package extension DiagnosticsStore {
    // MARK: - Синхронизация телеметрии и режимов окна браузера

    func applyBrowserPageTelemetry(_ snapshot: BrowserPageTelemetrySnapshot) {
        browserPageTelemetry = snapshot
    }

    func setBrowserInteractionMode(_ mode: BrowserInteractionMode) async {
        await setBrowserInteractiveTakeover(mode == .takeover)
    }

    func setBrowserViewportPreset(_ preset: BrowserViewportPreset) async {
        browserViewportPreset = preset
        guard let activeSessionID else { return }
        await port.setBrowserViewportPreset(activeSessionID, preset)
    }

    // MARK: - Навигация и управление историей

    func navigateBrowser(urlString: String) async {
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

    func browserGoBack() async {
        guard let activeSessionID else { return }
        await port.browserGoBack(activeSessionID)
    }

    func browserGoForward() async {
        guard let activeSessionID else { return }
        await port.browserGoForward(activeSessionID)
    }

    func browserReloadOrStop() async {
        guard let activeSessionID else { return }
        await port.browserReloadOrStop(activeSessionID)
    }

    // MARK: - Скриншот, внешний браузер, сброс сессии и Resume Agent

    func captureBrowserScreenshot() async {
        guard let capturedSessionID = activeSessionID else { return }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.captureBrowserScreenshot(capturedSessionID) },
            onSuccess: { artifact in
                if let artifact {
                    self.upsertArtifact(artifact)
                    self.showScreenshotSavedFeedback()
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    var canOpenCurrentURLInDefaultBrowser: Bool {
        resolvedExternalOpenURL != nil
    }

    var resolvedExternalOpenURL: URL? {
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

    func openCurrentURLInDefaultBrowser() async {
        guard let url = resolvedExternalOpenURL else { return }
        await port.openBrowserInDefaultBrowser(url)
    }

    func resetBrowserEphemeralSession() async {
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

    func resumeBrowserFromHandoff() async {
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

    // MARK: - Вспомогательные методы нормализации и обратной связи

    private func showScreenshotSavedFeedback() {
        screenshotFeedbackTask?.cancel()
        browserScreenshotSavedBannerVisible = true
        screenshotFeedbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(DiagnosticsStoreTokens.screenshotFeedbackDurationSeconds))
            guard !Task.isCancelled else { return }
            self?.browserScreenshotSavedBannerVisible = false
        }
    }

    static func normalizedExternalOrLocalURL(from rawInput: String) -> URL? {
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
}

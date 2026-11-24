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
        do {
            let updatedFacts = try await port.navigateBrowser(capturedSessionID, parsedURL)
            guard activeSessionID == capturedSessionID else { return }
            if let updatedFacts {
                browserHostFacts = updatedFacts
            }
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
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
        do {
            let artifact = try await port.captureBrowserScreenshot(capturedSessionID)
            guard activeSessionID == capturedSessionID else { return }
            if let artifact {
                upsertArtifact(artifact)
                showScreenshotSavedFeedback()
            }
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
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
        let updatedFacts = await port.resetBrowserEphemeralSession(capturedSessionID)
        guard activeSessionID == capturedSessionID else { return }
        browserHostFacts = updatedFacts
        browserPageTelemetry = BrowserPageTelemetrySnapshot()
        isBrowserTakeoverActive = false
    }

    func resumeBrowserFromHandoff() async {
        guard let capturedSessionID = activeSessionID else { return }
        lastErrorMessage = nil
        do {
            let updatedFacts = try await port.resumeBrowserFromHandoff(capturedSessionID)
            guard activeSessionID == capturedSessionID else { return }
            isBrowserTakeoverActive = false
            if let updatedFacts {
                browserHostFacts = updatedFacts
            }
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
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

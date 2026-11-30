// ABOUTME: Domain/Contracts/BrowserSandboxContracts.swift
// ROLE: Чистый контракт управления изолированной сессией веб-браузера без WebKit.
// BOUNDARIES: Запрещены import WebKit, прямые вызовы JavaScript и зависимость от AppStrings.
// CONTEXT: Протокольный контракт безопасного управления изолированным браузером без зависимости от WebKit.

package import Foundation

/// Доменный контракт управления эфемерной сессией браузера без `import WebKit`.
@MainActor
package protocol HardenedWebViewSessionControlling: AnyObject, Sendable {
    var hostFacts: BrowserHostFactsSnapshot { get }
    var isInteractiveTakeoverEnabled: Bool { get }

    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot
    func navigateByUser(to url: URL) async throws
    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot
    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot
    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult
    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool)
    func goBack()
    func goForward()
    func reloadOrStop()
    func setViewportPreset(_ preset: BrowserViewportPreset)
    func resetEphemeralData() async
    func resumeFromHandoff()
    func invalidate()
}

@MainActor
package extension HardenedWebViewSessionControlling {
    func loadHTMLString(_ html: String) async throws -> BrowserDOMSnapshot {
        try await loadHTMLString(html, baseURL: nil)
    }

    func invalidate() {}
}

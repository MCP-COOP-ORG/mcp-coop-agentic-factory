// ABOUTME: Domain/Contracts/BrowserSandboxContracts.swift
// ROLE: Чистый контракт управления изолированной сессией веб-браузера без WebKit.
// BOUNDARIES: Запрещены import WebKit, прямые вызовы JavaScript и зависимость от AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Доменный контракт управления эфемерной сессией браузера без `import WebKit`.
@MainActor
package protocol HardenedWebViewSessionControlling: AnyObject, Sendable {
    var hostFacts: BrowserHostFactsSnapshot { get }
    var isInteractiveTakeoverEnabled: Bool { get }

    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot
    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot
    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot
    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult
    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem
    @discardableResult
    func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL]
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool)
    func clearPendingHandoff()
}

@MainActor
package extension HardenedWebViewSessionControlling {
    func navigate(to url: URL) async throws -> BrowserDOMSnapshot {
        try await navigate(to: url, horizonMode: nil)
    }

    func loadHTMLString(_ html: String) async throws -> BrowserDOMSnapshot {
        try await loadHTMLString(html, baseURL: nil)
    }
}

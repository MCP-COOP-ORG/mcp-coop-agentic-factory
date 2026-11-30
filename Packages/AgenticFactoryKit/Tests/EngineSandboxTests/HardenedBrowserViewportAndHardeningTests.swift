// ABOUTME: EngineSandboxTests/HardenedBrowserViewportAndHardeningTests.swift
// ROLE: Тесты усиленной изоляции (fullscreen/media lockdown), смены viewport/User-Agent, сброса данных при смене горизонта и resumeFromHandoff.
// BOUNDARIES: Модульные Swift Testing тесты поверх HardenedWebViewSessionController и BrowserSessionRegistry.
// CONTEXT: Тестовый таргет EngineSandboxTests пакета AgenticFactoryKit.

import Domain
@testable import EngineSandbox
import Foundation
import Testing
import WebKit

@Suite("Hardened Browser XL Window & Security Hardening")
@MainActor
struct HardenedBrowserViewportAndHardeningTests {
    @Test
    func `Контроллер отключает fullscreen, WebInspector и всплывающие окна`() {
        let controller = HardenedWebViewSessionController(sessionID: UUID())
        defer { controller.webView.stopLoading() }

        #expect(controller.webView.configuration.preferences.isElementFullscreenEnabled == false)
        #expect(controller.webView.configuration.preferences.javaScriptCanOpenWindowsAutomatically == false)
        #expect(controller.webView.isInspectable == false)
    }

    @Test
    func `Переключение BrowserViewportPreset обновляет User-Agent и activeViewportPreset`() {
        let controller = HardenedWebViewSessionController(sessionID: UUID())
        defer { controller.webView.stopLoading() }

        #expect(controller.activeViewportPreset == .desktop)
        #expect((controller.webView.customUserAgent ?? "").isEmpty)

        controller.setViewportPreset(.tablet)
        #expect(controller.activeViewportPreset == .tablet)
        #expect(controller.webView.customUserAgent == SandboxTokens.browserTabletUserAgent)

        controller.setViewportPreset(.mobile)
        #expect(controller.activeViewportPreset == .mobile)
        #expect(controller.webView.customUserAgent == SandboxTokens.browserMobileUserAgent)

        controller.setViewportPreset(.desktop)
        #expect(controller.activeViewportPreset == .desktop)
        #expect((controller.webView.customUserAgent ?? "").isEmpty)
    }

    @Test
    func `navigateByUser при смене горизонта сбрасывает эфемерные данные перед применением новой политики`(
    ) async throws {
        let controller = HardenedWebViewSessionController(
            sessionID: UUID(),
            initialHorizonMode: .externalWeb
        )
        defer { controller.webView.stopLoading() }

        _ = try await controller.loadHTMLString(
            "<html><head><title>External</title></head><body>Hi</body></html>",
            baseURL: URL(string: "https://example.com/page")
        )
        #expect(!controller.hostFacts.visitedOrigins.isEmpty)

        // Переключаемся на localhost:4321 через navigateByUser:
        // даже если локальный сервер не запущен (ошибка соединения), горизонт должен смениться, а старые visitedOrigins
        // очиститься.
        let localURL = try #require(URL(string: "http://localhost:4321/app"))
        _ = try? await controller.navigateByUser(to: localURL)

        #expect(controller.hostFacts.horizonMode == .localDevPreview(port: 4321))
        #expect(!controller.hostFacts.visitedOrigins.contains("https://example.com"))
    }

    @Test
    func `resetEphemeralData и resumeFromHandoff очищают состояние сессии и возвращают Observe`() async throws {
        let controller = HardenedWebViewSessionController(sessionID: UUID())
        defer { controller.webView.stopLoading() }

        _ = try await controller.loadHTMLString(
            "<html><head><title>Sign in to your account</title></head><body>Enter your password</body></html>",
            baseURL: URL(string: "https://accounts.example.com/login")
        )
        #expect(controller.hostFacts.pendingHandoff != nil)

        controller.setInteractiveTakeoverEnabled(true)
        #expect(controller.isInteractiveTakeoverEnabled)

        controller.resumeFromHandoff()
        #expect(controller.hostFacts.pendingHandoff == nil)
        #expect(controller.isInteractiveTakeoverEnabled == false)

        await controller.resetEphemeralData()
        #expect(controller.hostFacts.visitedOrigins.isEmpty)
        #expect(controller.hostFacts.currentURL == nil)
        #expect(controller.pageTelemetry.lastHTTPStatusCode == nil)
    }

    @Test
    func `BrowserSessionRegistry.ensureSessionForUser создаёт сессию по запросу`() async throws {
        let registry = BrowserSessionRegistry()
        let sessionID = UUID()
        #expect(registry.session(for: sessionID) == nil)

        let session = try await registry.ensureSessionForUser(sessionID: sessionID)
        #expect(registry.session(for: sessionID) != nil)
        #expect(session.hostFacts.horizonMode == .externalWeb)
    }

    @Test
    func `navigateByUser с запрещённой схемой не сбрасывает активную localhost-сессию`() async throws {
        let controller = HardenedWebViewSessionController(
            sessionID: UUID(),
            initialHorizonMode: .localDevPreview(port: 3000)
        )
        defer { controller.webView.stopLoading() }

        _ = try await controller.loadHTMLString(
            "<html><head><title>Local App</title></head><body>OK</body></html>",
            baseURL: URL(string: "http://localhost:3000/dashboard")
        )
        let originsBefore = controller.hostFacts.visitedOrigins
        #expect(!originsBefore.isEmpty)

        let forbiddenURL = try #require(URL(string: "file:///etc/passwd"))
        await #expect(throws: BrowserSandboxError.blockedScheme("file")) {
            try await controller.navigateByUser(to: forbiddenURL)
        }

        #expect(controller.hostFacts.horizonMode == .localDevPreview(port: 3000))
        #expect(controller.hostFacts.visitedOrigins == originsBefore)
    }

    @Test
    func `BrowserSessionRegistry evicts LRU idle sessions and preserves active-turn sessions`() async throws {
        let activeSessionID = UUID()
        let idleOldID = UUID()
        let idleNewID = UUID()
        let registry = BrowserSessionRegistry(
            maxLiveSessions: 1,
            activeTurnChecker: { $0 == activeSessionID }
        )

        _ = try await registry.ensureSessionForUser(sessionID: activeSessionID)
        let oldController = try await registry.ensureSessionForUser(sessionID: idleOldID)
        _ = try await registry.ensureSessionForUser(sessionID: idleNewID)

        #expect(registry.session(for: activeSessionID) != nil)
        #expect(registry.session(for: idleOldID) == nil)
        #expect(registry.session(for: idleNewID) != nil)
        let concreteOld = try #require(oldController as? HardenedWebViewSessionController)
        #expect(concreteOld.webView.navigationDelegate == nil)
        await registry.invalidateAll()
    }
}

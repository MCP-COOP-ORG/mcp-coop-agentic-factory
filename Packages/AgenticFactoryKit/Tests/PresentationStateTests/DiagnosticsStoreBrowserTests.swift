// ABOUTME: PresentationStateTests/DiagnosticsStoreBrowserTests.swift
// ROLE: Модульные тесты BrowserSessionStore для XL-окна браузера: режимы Observe/Takeover, viewport-пресеты, URL-нормализация, внешний браузер, скриншоты и Resume Agent.
// BOUNDARIES: Тесты Swift Testing; без WebKit, AppKit или EngineSandbox.
// CONTEXT: Тестовый таргет PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("BrowserSessionStore Controls & Validation")
@MainActor
struct DiagnosticsStoreBrowserTests {
    @Test
    func `Переключение режимов Observe/Takeover и пресетов Viewport вызывает порт и обновляет стор`() async {
        let sessionID = UUID()
        var recordedTakeoverValues: [Bool] = []
        var recordedPreset: BrowserViewportPreset?

        var port = BrowserSessionActionPort()
        port.setBrowserInteractiveTakeover = { _, isActive in
            recordedTakeoverValues.append(isActive)
            return BrowserHostFactsSnapshot(currentURL: "https://example.com")
        }
        port.setBrowserViewportPreset = { _, preset in
            recordedPreset = preset
        }

        let store = BrowserSessionStore(activeSessionID: sessionID, port: port)
        #expect(store.browserInteractionMode == .observe)
        #expect(store.browserViewportPreset == .desktop)

        await store.setBrowserInteractionMode(.takeover)
        #expect(store.browserInteractionMode == .takeover)
        #expect(store.isBrowserTakeoverActive)
        #expect(recordedTakeoverValues == [true])

        await store.setBrowserViewportPreset(.mobile)
        #expect(store.browserViewportPreset == .mobile)
        #expect(recordedPreset == .mobile)
    }

    @Test
    func `Открытие во внешнем браузере разрешено только для http/https и блокирует about:blank и file://`() async {
        var openedURLs: [URL] = []
        var port = BrowserSessionActionPort()
        port.openBrowserInDefaultBrowser = { url in
            openedURLs.append(url)
        }

        let store = BrowserSessionStore(activeSessionID: UUID(), port: port)

        store.applyBrowserHostFacts(BrowserHostFactsSnapshot(currentURL: "about:blank"))
        #expect(!store.canOpenCurrentURLInDefaultBrowser)
        await store.openCurrentURLInDefaultBrowser()
        #expect(openedURLs.isEmpty)

        store.applyBrowserHostFacts(BrowserHostFactsSnapshot(currentURL: "file:///etc/passwd"))
        #expect(!store.canOpenCurrentURLInDefaultBrowser)
        await store.openCurrentURLInDefaultBrowser()
        #expect(openedURLs.isEmpty)

        store.applyBrowserHostFacts(BrowserHostFactsSnapshot(currentURL: "https://docs.swift.org/swift-book"))
        #expect(store.canOpenCurrentURLInDefaultBrowser)
        await store.openCurrentURLInDefaultBrowser()
        #expect(openedURLs.count == 1)
        #expect(openedURLs.first?.absoluteString == "https://docs.swift.org/swift-book")
    }

    @Test
    func `Нормализация URL в адресной строке разрешает домены/localhost и отклоняет опасные схемы`() {
        #expect(
            BrowserSessionStore.normalizedExternalOrLocalURL(from: "example.com/docs")?.absoluteString
                == "https://example.com/docs"
        )
        #expect(
            BrowserSessionStore.normalizedExternalOrLocalURL(from: "localhost:3000/login")?.absoluteString
                == "http://localhost:3000/login"
        )
        #expect(BrowserSessionStore.normalizedExternalOrLocalURL(from: "file:///etc/passwd") == nil)
        #expect(BrowserSessionStore.normalizedExternalOrLocalURL(from: "javascript:alert(1)") == nil)
        #expect(BrowserSessionStore.normalizedExternalOrLocalURL(from: "data:text/html,<h1>x</h1>") == nil)
    }

    @Test
    func `captureBrowserScreenshot добавляет артефакт через хук и включает баннер подтверждения`() async {
        let sessionID = UUID()
        let expectedArtifact = AgentArtifactItem(
            fileName: "browser-screenshot-test.png",
            kind: .image,
            artifactFilePath: "/tmp/browser-screenshot-test.png",
            byteCount: 128
        )
        var port = BrowserSessionActionPort()
        port.captureBrowserScreenshot = { _ in expectedArtifact }

        let diagnostics = DiagnosticsStore(activeSessionID: sessionID)
        let store = BrowserSessionStore(activeSessionID: sessionID, port: port)
        store.onScreenshotArtifactCaptured = { [weak diagnostics] artifact in
            diagnostics?.upsertArtifact(artifact)
        }
        await store.captureBrowserScreenshot()

        #expect(diagnostics.artifacts.contains(where: { $0.fileName == expectedArtifact.fileName }))
        #expect(store.browserScreenshotSavedBannerVisible)
    }

    @Test
    func `resumeBrowserFromHandoff снимает pendingHandoff и возвращает режим Observe`() async {
        let sessionID = UUID()
        var port = BrowserSessionActionPort()
        port.resumeBrowserFromHandoff = { _ in
            BrowserHostFactsSnapshot(currentURL: "https://example.com", pendingHandoff: nil)
        }

        let initialFacts = BrowserHostFactsSnapshot(
            currentURL: "https://example.com/login",
            pendingHandoff: BrowserHumanHandoffState(
                reason: .authenticationOrSSO,
                origin: "https://example.com",
                detectedSignal: "login"
            )
        )
        let store = BrowserSessionStore(
            activeSessionID: sessionID,
            browserHostFacts: initialFacts,
            isBrowserTakeoverActive: true,
            port: port
        )

        await store.resumeBrowserFromHandoff()
        #expect(store.browserHostFacts?.pendingHandoff == nil)
        #expect(store.isBrowserTakeoverActive == false)
        #expect(store.browserInteractionMode == .observe)
    }
}

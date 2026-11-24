// ABOUTME: PresentationStateTests/DiagnosticsStoreBrowserTests.swift
// ROLE: Модульные тесты DiagnosticsStore для XL-окна браузера: режимы Observe/Takeover, viewport-пресеты, URL-нормализация, внешний браузер, скриншоты и Resume Agent.
// BOUNDARIES: Тесты Swift Testing; без WebKit, AppKit или EngineSandbox.
// CONTEXT: Тестовый таргет PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("DiagnosticsStore Browser Controls & Validation")
@MainActor
struct DiagnosticsStoreBrowserTests {
    @Test
    func `Переключение режимов Observe/Takeover и пресетов Viewport вызывает порт и обновляет стор`() async {
        let sessionID = UUID()
        var recordedTakeoverValues: [Bool] = []
        var recordedPreset: BrowserViewportPreset?

        var port = DiagnosticsActionPort()
        port.setBrowserInteractiveTakeover = { _, isActive in
            recordedTakeoverValues.append(isActive)
            return BrowserHostFactsSnapshot(currentURL: "https://example.com")
        }
        port.setBrowserViewportPreset = { _, preset in
            recordedPreset = preset
        }

        let store = DiagnosticsStore(activeSessionID: sessionID, port: port)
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
        var port = DiagnosticsActionPort()
        port.openBrowserInDefaultBrowser = { url in
            openedURLs.append(url)
        }

        let store = DiagnosticsStore(activeSessionID: UUID(), port: port)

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
            DiagnosticsStore.normalizedExternalOrLocalURL(from: "example.com/docs")?.absoluteString
                == "https://example.com/docs"
        )
        #expect(
            DiagnosticsStore.normalizedExternalOrLocalURL(from: "localhost:3000/login")?.absoluteString
                == "http://localhost:3000/login"
        )
        #expect(DiagnosticsStore.normalizedExternalOrLocalURL(from: "file:///etc/passwd") == nil)
        #expect(DiagnosticsStore.normalizedExternalOrLocalURL(from: "javascript:alert(1)") == nil)
        #expect(DiagnosticsStore.normalizedExternalOrLocalURL(from: "data:text/html,<h1>x</h1>") == nil)
    }

    @Test
    func `captureBrowserScreenshot добавляет артефакт и включает баннер подтверждения`() async {
        let sessionID = UUID()
        let expectedArtifact = AgentArtifactItem(
            fileName: "browser-screenshot-test.png",
            kind: .image,
            artifactFilePath: "/tmp/browser-screenshot-test.png",
            byteCount: 128
        )
        var port = DiagnosticsActionPort()
        port.captureBrowserScreenshot = { _ in expectedArtifact }

        let store = DiagnosticsStore(activeSessionID: sessionID, port: port)
        await store.captureBrowserScreenshot()

        #expect(store.artifacts.contains(where: { $0.fileName == expectedArtifact.fileName }))
        #expect(store.browserScreenshotSavedBannerVisible)
    }

    @Test
    func `resumeBrowserFromHandoff снимает pendingHandoff и возвращает режим Observe`() async {
        let sessionID = UUID()
        var port = DiagnosticsActionPort()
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
        let store = DiagnosticsStore(
            activeSessionID: sessionID,
            initialSnapshot: DiagnosticsSnapshot(browserHostFacts: initialFacts),
            isBrowserTakeoverActive: true,
            port: port
        )

        await store.resumeBrowserFromHandoff()
        #expect(store.browserHostFacts?.pendingHandoff == nil)
        #expect(store.isBrowserTakeoverActive == false)
        #expect(store.browserInteractionMode == .observe)
    }
}

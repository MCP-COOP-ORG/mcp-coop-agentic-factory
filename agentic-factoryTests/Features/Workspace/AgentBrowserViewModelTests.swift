//
//  AgentBrowserViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Модульные SDD-тесты живого вьюера AgentBrowserViewModel, интеграции Human Handoff баннера в WorkspaceViewModel и 100% двуязычного паритета локализации AppStrings+BrowserSandbox (`en`/`ru`) (con-runtime-hardened-browser AC-7, AC-8)
//

import Foundation
import Testing
import WebKit
@testable import MCP_Coop_Agentic_Factory

@MainActor
private final class StubWebViewProvidingSession: HardenedWebViewProviding {
    let webView: WKWebView
    var hostFacts: BrowserHostFactsSnapshot
    private(set) var isInteractiveTakeoverEnabled: Bool = false

    init(hostFacts: BrowserHostFactsSnapshot = BrowserHostFactsSnapshot()) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        self.webView = WKWebView(frame: .zero, configuration: config)
        self.hostFacts = hostFacts
    }

    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot {
        BrowserDOMSnapshot(url: url.absoluteString, title: "", horizonMode: horizonMode ?? .externalWeb, interactiveElements: [], visibleTextExcerpt: "")
    }

    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot {
        BrowserDOMSnapshot(url: SandboxTokens.browserAboutBlankURLString, title: "", horizonMode: .externalWeb, interactiveElements: [], visibleTextExcerpt: html)
    }

    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        BrowserDOMSnapshot(url: hostFacts.currentURL ?? SandboxTokens.browserAboutBlankURLString, title: "", horizonMode: hostFacts.horizonMode, interactiveElements: [], visibleTextExcerpt: "")
    }

    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        BrowserActionExecutionResult(action: request.kind, refIndex: request.refIndex, appliedSummary: "ok")
    }

    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem {
        let path = "/tmp/\(sessionID.uuidString)/manual-shot.png"
        hostFacts = BrowserHostFactsSnapshot(
            horizonMode: hostFacts.horizonMode,
            currentURL: hostFacts.currentURL,
            currentOrigin: hostFacts.currentOrigin,
            visitedOrigins: hostFacts.visitedOrigins,
            blockedOrigins: hostFacts.blockedOrigins,
            latestScreenshotArtifactPath: path,
            quarantinedDownloadPaths: hostFacts.quarantinedDownloadPaths,
            detectedInjectionSignals: hostFacts.detectedInjectionSignals,
            pendingHandoff: hostFacts.pendingHandoff
        )
        return AgentArtifactItem(fileName: "manual-shot.png", kind: .image, artifactFilePath: path, byteCount: 512)
    }

    func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] { fileURLs }
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws {}
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool) { isInteractiveTakeoverEnabled = isEnabled }
    func clearPendingHandoff() {
        isInteractiveTakeoverEnabled = false
        hostFacts = BrowserHostFactsSnapshot(
            horizonMode: hostFacts.horizonMode,
            currentURL: hostFacts.currentURL,
            currentOrigin: hostFacts.currentOrigin,
            visitedOrigins: hostFacts.visitedOrigins,
            blockedOrigins: hostFacts.blockedOrigins,
            latestScreenshotArtifactPath: hostFacts.latestScreenshotArtifactPath,
            quarantinedDownloadPaths: hostFacts.quarantinedDownloadPaths,
            detectedInjectionSignals: hostFacts.detectedInjectionSignals,
            pendingHandoff: nil
        )
    }
}

@Suite("AgentBrowserViewModel, Workspace Handoff Flow & Browser L10n Parity Tests (AC-7, AC-8)", .serialized)
@MainActor
struct AgentBrowserViewModelTests {
    @Test("AC-7 & AC-8: Manages Read-Only default, Open Browser & Complete auto-takeover, manual screenshot to artifacts, and Resume Agent lifecycle")
    func managesModalTakeoverScreenshotAndResumeLifecycle() async throws {
        let workspaceVM = WorkspaceViewModel()
        #expect(workspaceVM.pendingBrowserHandoff == nil)
        #expect(workspaceVM.isSelectedAgentBrowserSubagent == false)

        // Переключение на [SA-4] Browser активирует признак браузерного саб-агента для кнопки Open Live Browser
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        workspaceVM.selectAgent(browserActor)
        #expect(workspaceVM.isSelectedAgentBrowserSubagent == true)

        // Проверка детектора браузерных шагов в таймлайне AgentOutput
        let navStep = ConversationAgentStepItem(kind: .tool(.browserNavigate), title: "Navigated", targetLabel: "https://swift.org")
        let delegateBrowserStep = ConversationAgentStepItem(kind: .tool(.delegateSubagent), title: "Delegated", targetLabel: "browser: inspect UI")
        let readStep = ConversationAgentStepItem(kind: .tool(.readFile), title: "Read", targetLabel: "README.md")
        #expect(navStep.representsBrowserActivity == true)
        #expect(delegateBrowserStep.representsBrowserActivity == true)
        #expect(readStep.representsBrowserActivity == false)

        var openRequests: [Bool] = []
        var resumedHookLists: [[String]] = []
        workspaceVM.onOpenBrowserViewerRequested = { enableTakeover in openRequests.append(enableTakeover) }
        workspaceVM.onResumeBrowserHandoffRequested = { hooks in resumedHookLists.append(hooks) }

        let handoff = BrowserHumanHandoffState(
            reason: .authenticationOrSSO,
            origin: "https://github.com",
            url: "https://github.com/login",
            detectedSignal: "/login"
        )
        workspaceVM.applyPendingBrowserHandoff(handoff)
        #expect(workspaceVM.pendingBrowserHandoff == handoff)

        // 1. Обычное открытие браузера сохраняет Read-Only режим (enableInteractiveTakeover == false)
        workspaceVM.requestOpenBrowserViewer(enableInteractiveTakeover: false)
        #expect(openRequests == [false])

        let initialFacts = BrowserHostFactsSnapshot(
            horizonMode: .externalWeb,
            currentURL: "https://github.com/login",
            currentOrigin: "https://github.com",
            visitedOrigins: ["https://github.com"],
            pendingHandoff: handoff
        )
        let stubSession = StubWebViewProvidingSession(hostFacts: initialFacts)
        let browserVM = AgentBrowserViewModel()

        var takeoverChanges: [Bool] = []
        var didResumeCount = 0
        var didDismissCount = 0
        let sessionID = UUID()

        browserVM.onSetInteractiveTakeover = { takeoverChanges.append($0) }
        browserVM.onCaptureScreenshot = { [weak stubSession] in
            try? await stubSession?.captureScreenshotToArtifacts(sessionID: sessionID)
        }
        browserVM.onResumeAgentAfterHandoff = { [weak workspaceVM, weak stubSession] in
            didResumeCount += 1
            stubSession?.clearPendingHandoff()
            workspaceVM?.applyPendingBrowserHandoff(nil)
        }
        browserVM.onDismiss = { didDismissCount += 1 }

        browserVM.configure(
            webViewSession: stubSession,
            hostFacts: initialFacts,
            pendingHandoff: handoff,
            enableInteractiveTakeoverImmediately: false
        )
        #expect(browserVM.isInteractiveTakeoverEnabled == false)
        #expect(stubSession.isInteractiveTakeoverEnabled == false)
        #expect(browserVM.displayAddressText == "https://github.com/login")

        // 2. Сценарий Open Browser & Complete из баннера Handoff сразу включает Interactive Takeover
        workspaceVM.requestOpenBrowserViewer(enableInteractiveTakeover: true)
        #expect(openRequests == [false, true])

        browserVM.configure(
            webViewSession: stubSession,
            hostFacts: initialFacts,
            pendingHandoff: handoff,
            enableInteractiveTakeoverImmediately: true
        )
        #expect(browserVM.isInteractiveTakeoverEnabled == true)
        #expect(stubSession.isInteractiveTakeoverEnabled == true)
        #expect(takeoverChanges.last == true)

        // 3. Ручной скриншот обновляет didJustSaveScreenshot и путь артефакта в hostFacts
        await browserVM.captureScreenshotToArtifacts()
        #expect(browserVM.didJustSaveScreenshot == true)
        #expect(browserVM.hostFacts.latestScreenshotArtifactPath == "/tmp/\(sessionID.uuidString)/manual-shot.png")

        // 4. Resume Agent сбрасывает pendingHandoff, выключает Interactive Takeover и закрывает модалку
        await browserVM.resumeAgentAfterHandoff()
        #expect(didResumeCount == 1)
        #expect(didDismissCount == 1)
        #expect(browserVM.pendingHandoff == nil)
        #expect(browserVM.isInteractiveTakeoverEnabled == false)
        #expect(stubSession.isInteractiveTakeoverEnabled == false)
        #expect(workspaceVM.pendingBrowserHandoff == nil)

        // 5. Прямой Resume Agent из баннера WorkspaceViewModel также очищает баннер и передаёт активные хуки
        workspaceVM.applyPendingBrowserHandoff(handoff)
        workspaceVM.requestResumeBrowserHandoff()
        #expect(workspaceVM.pendingBrowserHandoff == nil)
        #expect(resumedHookLists.count == 1)
    }

    @Test("AC-8: Verifies 100% English and Russian localization parity across AppStrings+BrowserSandbox")
    func verifiesEnglishAndRussianBrowserStringsParity() {
        let previousLanguage = LanguageManager.shared.currentLanguage
        defer { LanguageManager.shared.currentLanguage = previousLanguage }

        let collectStrings: () -> [String] = {
            [
                AppStrings.browserViewerModalTitle,
                AppStrings.browserViewerCloseTooltip,
                AppStrings.browserViewerAddressPlaceholder,
                AppStrings.browserViewerReadOnlyShieldLabel,
                AppStrings.browserViewerInteractiveActiveLabel,
                AppStrings.browserViewerHorizonBadgeText(for: .externalWeb),
                AppStrings.browserViewerHorizonBadgeText(for: .localDevPreview(port: 3_000)),
                AppStrings.browserViewerTakeScreenshotButton,
                AppStrings.browserViewerScreenshotSavedLabel,
                AppStrings.browserViewerInteractiveTakeoverToggle,
                AppStrings.browserViewerInteractiveTakeoverHint,
                AppStrings.browserViewerVisitedOriginsCount(2),
                AppStrings.browserViewerBlockedOriginsCount(1),
                AppStrings.browserViewerQuarantinedDownloadsCount(1),
                AppStrings.browserViewerInjectionSignalsCount(1),
                AppStrings.browserViewerEmptySessionTitle,
                AppStrings.browserViewerEmptySessionSubtitle,
                AppStrings.workspaceBrowserHandoffBannerTitle,
                AppStrings.workspaceBrowserHandoffReasonTitle(for: .authenticationOrSSO),
                AppStrings.workspaceBrowserHandoffReasonTitle(for: .paymentRequired),
                AppStrings.workspaceBrowserHandoffReasonTitle(for: .antiBotChallenge),
                AppStrings.workspaceBrowserHandoffSubtitle(reason: .antiBotChallenge, originOrURL: "https://example.com"),
                AppStrings.workspaceBrowserHandoffOpenAndCompleteButton,
                AppStrings.workspaceBrowserHandoffResumeAgentButton,
                AppStrings.workspaceOpenLiveBrowserButton,
                AppStrings.workspaceOpenLiveBrowserTooltip,
                AppStrings.workspaceOutputToolBrowserNavigateVerb,
                AppStrings.workspaceOutputToolBrowserSnapshotVerb,
                AppStrings.workspaceOutputToolBrowserActVerb,
                AppStrings.workspaceOutputToolBrowserScreenshotVerb
            ]
        }

        LanguageManager.shared.currentLanguage = .english
        let enValues = collectStrings()

        LanguageManager.shared.currentLanguage = .russian
        let ruValues = collectStrings()

        #expect(enValues.count == ruValues.count)
        for index in enValues.indices {
            #expect(!enValues[index].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!ruValues[index].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(enValues[index] != ruValues[index], "Expected localized difference at index \(index): '\(enValues[index])'")
        }
    }
}

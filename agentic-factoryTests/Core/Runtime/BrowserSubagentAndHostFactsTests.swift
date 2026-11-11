//
//  BrowserSubagentAndHostFactsTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты резидентного саб-агента [SA-4] Browser: декларативный паспорт в system-harness-catalog.json, физическое отсутствие мутирующих и shell-инструментов в AgentToolDispatcher, детерминированный конверт <browser_host_facts>, синхронизация портов SandboxEgressProxying и авто-пауза Human Handoff (con-runtime-hardened-browser AC-1, AC-3, AC-6, AC-7)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Тестовые дублёры сессии браузера и loopback-прокси (Sendable / Actor Isolation)

private actor SpyBrowserEgressProxy: SandboxEgressProxying {
    private(set) var recordedLoopbackPortSets: [Set<UInt16>] = []
    private let endpoint = SandboxEgressProxyEndpoint(port: 19_123, authToken: "spy-proxy-token")

    func start() async throws -> SandboxEgressProxyEndpoint { endpoint }
    func stop() async {}
    func currentEndpoint() async -> SandboxEgressProxyEndpoint? { endpoint }
    func setDomainAuthorizationHandler(_ handler: SandboxDomainAuthorizationHandler?) async {}
    func allowDomainForSession(_ domain: String) async {}
    func clearAllowedSessionDomains() async {}
    func allowedSessionDomains() async -> Set<String> { [] }
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) async {
        recordedLoopbackPortSets.append(ports)
    }
}

@MainActor
private final class MockHardenedBrowserSession: HardenedWebViewSessionControlling {
    var horizonMode: BrowserNetworkHorizonMode
    var currentURL: String?
    var currentOrigin: String?
    var visitedOrigins: [String] = []
    var blockedOrigins: [String] = []
    var latestScreenshotPath: String?
    var quarantinedDownloads: [String] = []
    var injectionSignals: [String] = []
    var pendingHandoff: BrowserHumanHandoffState?
    var isInteractiveTakeoverEnabled: Bool = false

    var simulatedTitle: String = "Documentation Page"
    var simulatedVisibleText: String = "Welcome to developer docs."
    var simulatedElements: [BrowserDOMElementRef] = [
        BrowserDOMElementRef(refIndex: 1, role: "button", label: "Continue", tagName: "button")
    ]

    init(initialHorizonMode: BrowserNetworkHorizonMode = .externalWeb) {
        self.horizonMode = initialHorizonMode
    }

    var hostFacts: BrowserHostFactsSnapshot {
        BrowserHostFactsSnapshot(
            horizonMode: horizonMode,
            currentURL: currentURL,
            currentOrigin: currentOrigin,
            visitedOrigins: visitedOrigins,
            blockedOrigins: blockedOrigins,
            latestScreenshotArtifactPath: latestScreenshotPath,
            quarantinedDownloadPaths: quarantinedDownloads,
            detectedInjectionSignals: injectionSignals,
            pendingHandoff: pendingHandoff
        )
    }

    func navigate(to url: URL, horizonMode requestedMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot {
        if let requestedMode {
            self.horizonMode = requestedMode
        }
        switch BrowserSplitHorizonPolicy.validateNavigationURL(url, horizonMode: self.horizonMode) {
        case .success:
            break
        case let .failure(err):
            switch err {
            case let .blockedScheme(scheme):
                blockedOrigins.append("\(scheme)://")
            case let .blockedHorizonOrigin(origin):
                blockedOrigins.append(origin)
            default:
                break
            }
            throw err
        }

        currentURL = url.absoluteString
        currentOrigin = BrowserSplitHorizonPolicy.canonicalOrigin(for: url)
        if let origin = currentOrigin, !visitedOrigins.contains(origin) {
            visitedOrigins.append(origin)
        }
        pendingHandoff = BrowserSplitHorizonPolicy.detectHumanHandoff(
            url: url,
            pageTitle: simulatedTitle,
            visibleTextSnippet: simulatedVisibleText
        )
        if let handoff = pendingHandoff, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        return try await captureDOMSnapshot()
    }

    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot {
        simulatedVisibleText = html
        return try await captureDOMSnapshot()
    }

    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        let signals = BrowserSplitHorizonPolicy.detectPromptInjectionSignals(in: [simulatedTitle, simulatedVisibleText])
        for signal in signals where !injectionSignals.contains(signal) {
            injectionSignals.append(signal)
        }
        if let rawURL = currentURL, let parsed = URL(string: rawURL) {
            pendingHandoff = BrowserSplitHorizonPolicy.detectHumanHandoff(
                url: parsed,
                pageTitle: simulatedTitle,
                visibleTextSnippet: simulatedVisibleText
            )
        }
        return BrowserDOMSnapshot(
            url: currentURL ?? SandboxTokens.browserAboutBlankURLString,
            title: simulatedTitle,
            horizonMode: horizonMode,
            interactiveElements: simulatedElements,
            visibleTextExcerpt: simulatedVisibleText,
            detectedInjectionSignals: signals
        )
    }

    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        if let handoff = pendingHandoff, !isInteractiveTakeoverEnabled {
            throw BrowserSandboxError.humanHandoffRequired(handoff)
        }
        guard let refIndex = request.refIndex,
              simulatedElements.contains(where: { $0.refIndex == refIndex }) else {
            throw BrowserSandboxError.invalidElementReference(request.refIndex ?? 0)
        }
        return BrowserActionExecutionResult(
            action: request.kind,
            refIndex: refIndex,
            appliedSummary: "Clicked [ref=\(refIndex)]",
            resultingURL: currentURL,
            resultingTitle: simulatedTitle
        )
    }

    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem {
        let path = "/tmp/\(sessionID.uuidString)/browser-screenshot-test.png"
        latestScreenshotPath = path
        return AgentArtifactItem(
            fileName: "browser-screenshot-test.png",
            kind: .image,
            actorTag: .subAgent(index: SandboxTokens.browserDefaultSubagentIndex),
            artifactFilePath: path,
            byteCount: 2_048
        )
    }

    func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] { fileURLs }
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws { horizonMode = mode }
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool) { isInteractiveTakeoverEnabled = isEnabled }
    func clearPendingHandoff() {
        pendingHandoff = nil
        isInteractiveTakeoverEnabled = false
    }
}

// MARK: - Набор тестов [SA-4] Browser и <browser_host_facts>

@Suite("[SA-4] Browser Subagent Role Isolation, Host Facts & Human Handoff Tests (AC-1, AC-6, AC-7)", .serialized)
struct BrowserSubagentAndHostFactsTests {
    private enum TestTokens {
        static let browserRoleSlug = "browser"
    }

    @Test("AC-1: Loads [SA-4] Browser from system-harness-catalog.json with zero FS/shell/MCP privileges and physically excludes write_file, edit_file, and run_command from AgentToolDispatcher")
    @MainActor
    func verifiesBrowserSubagentCatalogRoleAndPhysicalToolIsolation() async throws {
        let provider = DefaultSystemHarnessProvider.shared
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)

        #expect(provider.declaredSquadAgents.contains(browserActor))

        let roleSpec = provider.roleSpec(for: browserActor)
        #expect(roleSpec.roleSlug == TestTokens.browserRoleSlug)
        #expect(roleSpec.filesystemWriteAllowed == false)
        #expect(roleSpec.mcpAccessPolicy == .none)
        #expect(
            roleSpec.allowedToolKinds == [
                .browserNavigate,
                .browserSnapshot,
                .browserAct,
                .browserScreenshot
            ]
        )

        let registry = BrowserSessionRegistry(
            sessionFactory: { _, _, mode, _, _ in MockHardenedBrowserSession(initialHorizonMode: mode) }
        )
        let sa4Dispatcher = AgentToolDispatcher(
            systemHarnessProvider: provider,
            browserSessionRegistry: registry,
            allowedToolKinds: Set(roleSpec.allowedToolKinds)
        )

        let registeredNames = Set(sa4Dispatcher.registeredDefinitions.map(\.name))
        #expect(
            registeredNames == [
                AgentToolTokens.browserNavigateToolName,
                AgentToolTokens.browserSnapshotToolName,
                AgentToolTokens.browserActToolName,
                AgentToolTokens.browserScreenshotToolName
            ]
        )
        #expect(!registeredNames.contains(AgentToolKind.writeFile.rawValue))
        #expect(!registeredNames.contains(AgentToolKind.editFile.rawValue))
        #expect(!registeredNames.contains(AgentToolKind.runCommand.rawValue))

        // Попытка прямого вызова write_file / edit_file / run_command в диспетчере SA-4 физически отклоняется
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-sa4-dispatch-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let context = SandboxTestSupport.makeProjectToolContext(rootURL: tempRoot, actorTag: browserActor)

        for forbiddenTool in [AgentToolKind.writeFile, .editFile, .runCommand] {
            let outcome = await sa4Dispatcher.dispatch(
                call: AgentToolCall(id: "call_forbidden_\(forbiddenTool.rawValue)", toolName: forbiddenTool.rawValue, argumentsJSON: "{}"),
                context: context
            )
            #expect(outcome.result.isError == true)
            #expect(outcome.result.content.contains(forbiddenTool.rawValue))
        }
    }

    @Test("AC-3, AC-6 & AC-7: Appends deterministic <browser_host_facts> across all 4 browser_* tools, syncs SandboxEgressProxying loopback ports, and pauses on SSO, Payment, and Anti-Bot handoff")
    @MainActor
    func verifiesHostFactsLoopbackPortSyncAndHumanHandoffAutoPause() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-browser-tools-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let spyProxy = SpyBrowserEgressProxy()
        var mockSessionsByID: [UUID: MockHardenedBrowserSession] = [:]
        var triggeredHandoffs: [BrowserHumanHandoffState] = []
        var capturedArtifacts: [AgentArtifactItem] = []

        let registry = BrowserSessionRegistry(
            egressProxyService: spyProxy,
            sessionFactory: { sessionID, _, mode, _, _ in
                let mock = MockHardenedBrowserSession(initialHorizonMode: mode)
                mockSessionsByID[sessionID] = mock
                return mock
            }
        )
        registry.onHandoffTriggered = { _, state in triggeredHandoffs.append(state) }
        registry.onArtifactProduced = { _, item, _ in capturedArtifacts.append(item) }

        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        let context = SandboxTestSupport.makeProjectToolContext(rootURL: tempRoot, actorTag: browserActor)

        let navigateTool = BrowserNavigateToolExecutor(registry: registry)
        let snapshotTool = BrowserSnapshotToolExecutor(registry: registry)
        let actTool = BrowserActToolExecutor(registry: registry)
        let screenshotTool = BrowserScreenshotToolExecutor(registry: registry)

        // 1. Навигация в External Web + проверка <untrusted_web_content> и <browser_host_facts>
        let navSuccess = await navigateTool.execute(
            callID: "nav_1",
            argumentsJSON: #"{"url":"https://docs.example.com/start","horizon_mode":"external_web"}"#,
            context: context
        )
        #expect(navSuccess.isError == false)
        #expect(navSuccess.content.contains(BrowserEnvelopeSyntaxTokens.untrustedOpenTag))
        #expect(navSuccess.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))
        #expect(navSuccess.content.contains("visited_origins: https://docs.example.com"))

        // 2. Блокировка локального адреса в External Web также возвращает достоверный <browser_host_facts>
        let navBlocked = await navigateTool.execute(
            callID: "nav_blocked",
            argumentsJSON: #"{"url":"http://127.0.0.1:3000/admin"}"#,
            context: context
        )
        #expect(navBlocked.isError == true)
        #expect(navBlocked.content.contains("blocked_origins: http://127.0.0.1:3000"))
        #expect(navBlocked.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsCloseTag))

        // 3. Переключение в Local Dev Preview (port: 3000) синхронизирует порт с SandboxEgressProxying
        let localNav = await navigateTool.execute(
            callID: "nav_local",
            argumentsJSON: #"{"url":"http://127.0.0.1:3000/preview","horizon_mode":"local_dev_preview","local_preview_port":3000}"#,
            context: context
        )
        #expect(localNav.isError == false)
        #expect(localNav.content.contains("horizon_mode: local_dev_preview:3000"))
        let recordedPortSets = await spyProxy.recordedLoopbackPortSets
        #expect(recordedPortSets.last == Set([UInt16(3_000)]))

        // 4. browser_snapshot, browser_act и browser_screenshot детерминированно дописывают <browser_host_facts>
        let snapResult = await snapshotTool.execute(callID: "snap_1", argumentsJSON: "{}", context: context)
        #expect(snapResult.isError == false)
        #expect(snapResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        let actResult = await actTool.execute(
            callID: "act_1",
            argumentsJSON: #"{"action":"click","ref":1}"#,
            context: context
        )
        #expect(actResult.isError == false)
        #expect(actResult.content.contains("Clicked [ref=1]"))
        #expect(actResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        let shotResult = await screenshotTool.execute(callID: "shot_1", argumentsJSON: "{}", context: context)
        #expect(shotResult.isError == false)
        #expect(capturedArtifacts.count == 1)
        #expect(shotResult.content.contains("latest_screenshot_artifact: /tmp/\(context.sessionID.uuidString)/browser-screenshot-test.png"))

        // 5. Авто-пауза Human Handoff для всех 3 категорий (.authenticationOrSSO, .paymentRequired, .antiBotChallenge) без обхода
        let activeMock = try #require(mockSessionsByID[context.sessionID])
        let handoffScenarios: [(url: String, title: String, text: String, expectedReason: BrowserHumanHandoffReason)] = [
            (
                "https://accounts.google.com/o/oauth2/v2/auth",
                "Sign in - Google Accounts",
                "Enter your password and two-factor authentication code",
                .authenticationOrSSO
            ),
            (
                "https://checkout.stripe.com/c/pay/cs_live_123",
                "Secure Checkout",
                "Card number and billing address",
                .paymentRequired
            ),
            (
                "https://portal.example.com/challenge",
                "Just a moment...",
                "Verify you are human with Cloudflare Turnstile",
                .antiBotChallenge
            )
        ]

        for (index, scenario) in handoffScenarios.enumerated() {
            activeMock.clearPendingHandoff()
            activeMock.simulatedTitle = scenario.title
            activeMock.simulatedVisibleText = scenario.text

            let handoffOutcome = await navigateTool.execute(
                callID: "handoff_\(index)",
                argumentsJSON: #"{"url":"\#(scenario.url)","horizon_mode":"external_web"}"#,
                context: context
            )
            #expect(handoffOutcome.isError == false)
            #expect(handoffOutcome.content.hasPrefix(AgentToolTokens.browserHumanHandoffRequiredPrefix))
            #expect(handoffOutcome.content.contains(scenario.expectedReason.rawValue))
            #expect(handoffOutcome.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))
            #expect(triggeredHandoffs.last?.reason == scenario.expectedReason)

            // Пока handoff активен, попытка browser_act также немедленно возвращает HUMAN_HANDOFF_REQUIRED без клика
            let blockedAct = await actTool.execute(
                callID: "act_during_handoff_\(index)",
                argumentsJSON: #"{"action":"click","ref":1}"#,
                context: context
            )
            #expect(blockedAct.content.hasPrefix(AgentToolTokens.browserHumanHandoffRequiredPrefix))
        }

        await registry.invalidateSession(context.sessionID)
        let afterInvalidatePorts = await spyProxy.recordedLoopbackPortSets.last
        #expect(afterInvalidatePorts == Set())
    }
}

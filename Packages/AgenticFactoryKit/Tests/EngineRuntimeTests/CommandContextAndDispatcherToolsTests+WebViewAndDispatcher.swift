// ABOUTME: EngineRuntimeTests/CommandContextAndDispatcherToolsTests+WebViewAndDispatcher.swift
// ROLE: Тесты браузерных исполнителей (BrowserToolExecutors) и диспетчера AgentToolDispatcher с проверкой хуков и графа.
// BOUNDARIES: Без реальных WKWebView, внешних процессов или UI-диалогов; все системные контуры замокированы.
// CONTEXT: Расширение тестового сьюта CommandContextAndDispatcherToolsTests в EngineRuntimeTests.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

private enum BrowserTestMetrics {
    static let screenshotByteCount = 2048
}

@MainActor
private final class MockWebViewSession: HardenedWebViewSessionControlling {
    var hostFacts: BrowserHostFactsSnapshot
    var isInteractiveTakeoverEnabled: Bool = false
    var nextHandoffOnAction: BrowserHumanHandoffState?

    init(initialHorizonMode: BrowserNetworkHorizonMode) {
        self.hostFacts = BrowserHostFactsSnapshot(
            horizonMode: initialHorizonMode,
            currentURL: "https://docs.swift.org",
            currentOrigin: "https://docs.swift.org",
            visitedOrigins: ["https://docs.swift.org"]
        )
    }

    // swiftlint:disable:next async_without_await
    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot {
        let mode = horizonMode ?? hostFacts.horizonMode
        hostFacts = BrowserHostFactsSnapshot(
            horizonMode: mode,
            currentURL: url.absoluteString,
            currentOrigin: url.host.map { "https://\($0)" },
            visitedOrigins: [url.absoluteString]
        )
        return BrowserDOMSnapshot(
            url: url.absoluteString,
            title: "Swift Docs",
            horizonMode: mode,
            interactiveElements: [BrowserDOMElementRef(
                refIndex: 1,
                role: "button",
                label: "Search",
                tagName: "button"
            )],
            visibleTextExcerpt: "Welcome to Swift 6"
        )
    }

    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot {
        try await captureDOMSnapshot()
    }

    // swiftlint:disable:next async_without_await
    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        BrowserDOMSnapshot(
            url: hostFacts.currentURL ?? "about:blank",
            title: "Swift Docs",
            horizonMode: hostFacts.horizonMode,
            interactiveElements: [BrowserDOMElementRef(
                refIndex: 1,
                role: "button",
                label: "Search",
                tagName: "button"
            )],
            visibleTextExcerpt: "Snapshot body"
        )
    }

    // swiftlint:disable:next async_without_await
    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        if let handoff = nextHandoffOnAction {
            hostFacts = BrowserHostFactsSnapshot(
                horizonMode: hostFacts.horizonMode,
                currentURL: hostFacts.currentURL,
                currentOrigin: hostFacts.currentOrigin,
                pendingHandoff: handoff
            )
        }
        return BrowserActionExecutionResult(
            action: request.kind,
            refIndex: request.refIndex,
            appliedSummary: "Clicked Search button",
            resultingURL: hostFacts.currentURL,
            resultingTitle: "Swift Docs"
        )
    }

    // swiftlint:disable:next async_without_await
    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem {
        AgentArtifactItem(
            fileName: "browser-shot.png",
            kind: .image,
            artifactFilePath: "/tmp/\(sessionID.uuidString)/browser-shot.png",
            byteCount: BrowserTestMetrics.screenshotByteCount
        )
    }

    // swiftlint:disable:next async_without_await
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws {
        hostFacts = BrowserHostFactsSnapshot(horizonMode: mode, currentURL: hostFacts.currentURL)
    }

    func navigateByUser(to url: URL) async throws {
        _ = try await navigate(to: url, horizonMode: nil)
    }

    func goBack() {}
    func goForward() {}
    func reloadOrStop() {}

    func setViewportPreset(_ preset: BrowserViewportPreset) {}

    // swiftlint:disable:next async_without_await
    func resetEphemeralData() async {
        hostFacts = BrowserHostFactsSnapshot(horizonMode: hostFacts.horizonMode)
    }

    func resumeFromHandoff() {
        isInteractiveTakeoverEnabled = false
    }

    func setInteractiveTakeoverEnabled(_ isEnabled: Bool) {
        isInteractiveTakeoverEnabled = isEnabled
    }
}

extension CommandContextAndDispatcherToolsTests {
    @Test
    @MainActor
    func `BrowserToolExecutors append <browser_host_facts> and surface Human Handoff`() async {
        var createdSession: MockWebViewSession?
        let registry = BrowserSessionRegistry(
            sessionFactory: { _, _, mode, _, _ in
                let session = MockWebViewSession(initialHorizonMode: mode)
                createdSession = session
                return session
            }
        )
        let context = makeContext(
            rootURL: FileManager.default.temporaryDirectory,
            actorTag: AgentInstanceID(roleSlug: "browser", ordinal: 1)
        )

        let navExecutor = BrowserNavigateToolExecutor(registry: registry)
        let navResult = await navExecutor.execute(
            callID: "b-nav",
            argumentsJSON: #"{"url":"https://swift.org/documentation","horizon_mode":"external_web"}"#,
            context: context
        )
        #expect(!navResult.isError)
        #expect(navResult.content.contains(BrowserEnvelopeSyntaxTokens.untrustedOpenTag))
        #expect(navResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        createdSession?.nextHandoffOnAction = BrowserHumanHandoffState(
            reason: .botDetectionOrCaptcha,
            origin: "https://swift.org",
            detectedSignal: "cf-turnstile"
        )

        let actExecutor = BrowserActToolExecutor(registry: registry)
        let handoffResult = await actExecutor.execute(
            callID: "b-act",
            argumentsJSON: #"{"action":"click","ref":1}"#,
            context: context
        )
        #expect(!handoffResult.isError)
        #expect(handoffResult.content.contains(AgentToolTokens.browserHumanHandoffRequiredPrefix))
        #expect(handoffResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        let shotExecutor = BrowserScreenshotToolExecutor(registry: registry)
        let shotResult = await shotExecutor.execute(callID: "b-shot", argumentsJSON: "{}", context: context)
        #expect(!shotResult.isError)
        #expect(shotResult.content.contains("browser-shot.png"))
        #expect(shotResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))
    }

    @Test
    func `AgentToolDispatcher gates PreToolUse/PostToolUse hooks, disabled graph mode, and unknown tools`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("af-disp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let recordedEvents = MutexBox<[AgentHookEventKind]>([])
        let allowingHooks = MockHookDispatcher(blockPreToolReason: nil, recordedEvents: recordedEvents)
        let dispatcher = AgentToolDispatcher(hookDispatcher: allowingHooks)
        let context = makeContext(rootURL: tempRoot)

        let unknownOutcome = await dispatcher.dispatch(
            call: AgentToolCall(id: "c-unknown", toolName: "nonexistent_tool", argumentsJSON: "{}"),
            context: context
        )
        #expect(unknownOutcome.result.isError)
        #expect(unknownOutcome.emittedLogs.contains(where: { $0.level == .error }))

        let disabledGraphOutcome = await dispatcher.dispatch(
            call: AgentToolCall(id: "c-ctx", toolName: AgentToolTokens.queryContextToolName, argumentsJSON: "{}"),
            context: makeContext(rootURL: tempRoot, graphMode: .disabled)
        )
        #expect(disabledGraphOutcome.result.isError)

        let writeOutcome = await dispatcher.dispatch(
            call: AgentToolCall(
                id: "c-write",
                toolName: AgentToolTokens.writeFileToolName,
                argumentsJSON: #"{"path":"hello.txt","content":"world"}"#
            ),
            context: context
        )
        #expect(!writeOutcome.result.isError)
        #expect(writeOutcome.argumentSummary == "hello.txt")
        #expect(recordedEvents.value == [.preToolUse, .postToolUse])

        let blockingEvents = MutexBox<[AgentHookEventKind]>([])
        let blockingDispatcher = AgentToolDispatcher(
            hookDispatcher: MockHookDispatcher(
                blockPreToolReason: "Security policy block",
                recordedEvents: blockingEvents
            )
        )
        let blockedOutcome = await blockingDispatcher.dispatch(
            call: AgentToolCall(
                id: "c-blocked",
                toolName: AgentToolTokens.writeFileToolName,
                argumentsJSON: #"{"path":"blocked.txt","content":"nope"}"#
            ),
            context: context
        )
        #expect(blockedOutcome.result.isError)
        #expect(blockedOutcome.result.content.contains("Security policy block"))
        #expect(blockingEvents.value == [.preToolUse])
        #expect(!FileManager.default.fileExists(atPath: tempRoot.appendingPathComponent("blocked.txt").path))
    }
}

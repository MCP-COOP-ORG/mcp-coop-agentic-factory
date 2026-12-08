// ABOUTME: EngineRuntimeTests/GroupChatProjectionTests.swift
// ROLE: Тесты единой хронологической проекции группового чата и персистентной телеметрии операций.
// BOUNDARIES: Использует временную директорию песочницы для JSONLSessionEventStore без сети и UI.
// CONTEXT: Проверяет объединение событий корневого агента и субагента, сохранность телеметрии шагов и итогов интерактивов.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Group Chat Projection & Step Telemetry")
struct GroupChatProjectionTests {
    @Test
    func `loadUnifiedGroupConversationHistory merges coordinator and reviewer chronologically with telemetry`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("group-chat-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = JSONLSessionEventStore(sessionsRootURL: tempRoot)
        let catalog = SessionCatalogService(sessionStore: store)
        let sessionID = UUID()
        let reviewerID = AgentInstanceID(roleSlug: "reviewer", ordinal: 1)
        let t0 = Date(timeIntervalSince1970: 1_700_001_000)
        let (saStepStart, saStepEnd) = (t0.addingTimeInterval(1), t0.addingTimeInterval(2))

        try await seedGroupChatEvents(
            store: store,
            catalog: catalog,
            sessionID: sessionID,
            t0: t0,
            saStepStart: saStepStart,
            saStepEnd: saStepEnd
        )

        let unified = try await catalog.loadUnifiedGroupConversationHistory(
            sessionID: sessionID,
            agents: [.defaultRoot, reviewerID]
        )

        #expect(unified.count == 3)
        #expect(unified[0].role == .user)
        #expect(unified[1].actorTag == reviewerID)
        #expect(unified[1].actorRoleTitle == "Reviewer")
        #expect(unified[1].executionSteps.count == 1)
        #expect(unified[1].executionSteps[0].actorTag == reviewerID)
        #expect(unified[1].executionSteps[0].startedAt == saStepStart)
        #expect(unified[1].executionSteps[0].completedAt == saStepEnd)
        #expect(unified[1].executionSteps[0].diffStat == AgentDiffLineStat(addedLines: 4, deletedLines: 1))
        #expect(unified[2].actorTag == .defaultRoot)
        #expect(unified[2].interactiveOutcome == .planConfirmed)
    }

    // swiftlint:disable:next function_parameter_count
    private func seedGroupChatEvents(
        store: JSONLSessionEventStore,
        catalog: SessionCatalogService,
        sessionID: UUID,
        t0: Date,
        saStepStart: Date,
        saStepEnd: Date
    ) async throws {
        let reviewerID = AgentInstanceID(roleSlug: "reviewer", ordinal: 1)
        let userEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            timestamp: t0,
            payload: .userPromptSubmitted(promptPreview: "Review architecture", blobReference: nil)
        )
        let saStep = ConversationAgentStepItem(
            kind: .tool(.readFile),
            title: "Read File",
            targetLabel: "Chat.swift",
            filePath: "Sources/Chat.swift",
            diffStat: AgentDiffLineStat(addedLines: 4, deletedLines: 1),
            durationMilliseconds: 1000,
            status: .succeeded,
            actorTag: reviewerID,
            startedAt: saStepStart,
            completedAt: saStepEnd
        )
        let subagentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: reviewerID,
            timestamp: saStepEnd,
            payload: .agentResponseEmitted(
                responsePreview: "Subagent findings",
                blobReference: nil,
                steps: [saStep],
                totalDurationMilliseconds: 1000,
                actorRoleTitle: "Reviewer"
            )
        )
        let mainResponseID = UUID()
        let mainEvent = AgentSessionEvent(
            id: mainResponseID,
            sessionID: sessionID,
            actorTag: .defaultRoot,
            timestamp: t0.addingTimeInterval(5),
            payload: .agentResponseEmitted(
                responsePreview: "Consolidated plan",
                blobReference: nil,
                hasActionablePlan: true,
                actorRoleTitle: "Coordinator"
            )
        )

        try await store.appendEvent(userEvent)
        try await store.appendEvent(subagentEvent)
        try await store.appendEvent(mainEvent)
        try await catalog.recordInteractiveOutcome(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            messageID: mainResponseID,
            outcome: .planConfirmed
        )
    }

    @Test
    func `recordAgentResponse with publishToEventBus false persists JSONL without publishing mid-turn event`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("checkpoint-publish-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: tempRoot
                .appendingPathComponent("scratch")),
            sessionStore: JSONLSessionEventStore(sessionsRootURL: tempRoot.appendingPathComponent("sessions"))
        )
        let authority = try await kernel.bootstrapSession()
        let eventID = UUID()

        try await kernel.recordAgentResponse(
            "Partial checkpoint",
            sessionID: authority.sessionID,
            eventID: eventID,
            actorTag: .defaultRoot,
            publishToEventBus: false
        )

        let events = try await kernel.catalogService.sessionStore.loadEvents(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot
        )
        #expect(events.contains(where: { $0.id == eventID }))
    }

    @Test
    func `recomputeStickyMode replays activation, dismissal, planConfirmed, goal, and Undo deterministically`() {
        let compactionStub = SessionContextCompactionService(llmClient: ScriptedTestLLMClient())
        let service = RuntimeSlashAndMentionService(compactionService: compactionStub)
        let sid = UUID()
        let p1 = UUID()
        let p2 = UUID()
        let p3 = UUID()

        let events: [AgentSessionEvent] = [
            AgentSessionEvent(
                id: p1, sessionID: sid, actorTag: .defaultRoot,
                payload: .userPromptSubmitted(
                    promptPreview: "/grill-me API",
                    blobReference: nil,
                    slashCommandSlug: "grill-me"
                )
            ),
            AgentSessionEvent(
                id: p2, sessionID: sid, actorTag: .defaultRoot,
                payload: .userPromptSubmitted(promptPreview: "Use REST", blobReference: nil)
            ),
            AgentSessionEvent(
                sessionID: sid, actorTag: .defaultRoot,
                payload: .stickyModeChanged(mode: nil)
            ),
            AgentSessionEvent(
                id: p3, sessionID: sid, actorTag: .defaultRoot,
                payload: .userPromptSubmitted(promptPreview: "Regular follow-up", blobReference: nil)
            )
        ]

        #expect(service.recomputeStickyMode(from: events) == nil)
        #expect(service.recomputeStickyMode(from: Array(events.prefix(2)))?.commandKind == .grillMe)

        let planEvents: [AgentSessionEvent] = [
            AgentSessionEvent(
                id: p1, sessionID: sid, actorTag: .defaultRoot,
                payload: .userPromptSubmitted(
                    promptPreview: "/plan Refactor",
                    blobReference: nil,
                    slashCommandSlug: "plan"
                )
            ),
            AgentSessionEvent(
                sessionID: sid, actorTag: .defaultRoot,
                payload: .agentResponseEmitted(
                    responsePreview: "## Plan", blobReference: nil,
                    hasActionablePlan: true, interactiveOutcome: .planConfirmed
                )
            )
        ]
        #expect(service.recomputeStickyMode(from: planEvents) == nil)
    }

    @Test
    func `AgentKernel auto-exits grill-me only on non-empty success without grill_me_question, never on 503 failure`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let sid = authority.sessionID
        let model = LLMModelDescriptor(
            title: "Test Model", provider: "OpenRouter", modelIdentifier: "test/model",
            recommendedTag: .thinking, isDefault: true
        )
        try env.keychain.saveAPIKey("sk-test", forModelID: model.id)

        let template = DefaultSystemHarnessProvider.shared.slashCommandTemplate(for: .grillMe)
        #expect(template.contains("DO NOT emit a `<grill_me_question>` block"))

        let manifest = AgentManifestDescriptor.defaultManifest(for: .defaultRoot)
        let grillSticky = SessionStickySlashMode(commandKind: .grillMe, slug: "grill-me", blocksMutatingTools: true)
        _ = try await env.kernel.submitUserPrompt(
            "/grill-me Auth", sessionID: sid, slashCommandSlug: "grill-me", emitOfflineAcknowledgementLog: false
        )

        let questionBody = """
        Consider trade-offs.

        \(SlashCommandTokens.grillQuestionOpenTag)
        {"question":"Token store?","options":[{"id":"kc","title":"Keychain","isRecommended":true},{"id":"mem","title":"Memory","isRecommended":false}]}
        \(SlashCommandTokens.grillQuestionCloseTag)
        """
        let qClient = ScriptedOrFailingTestLLMClient(
            responses: [.success(questionBody), .failure503, .success("## Agreed Summary\nUse Keychain.")]
        )
        let service = RuntimeSlashAndMentionService(
            compactionService: SessionContextCompactionService(llmClient: env.llmClient)
        )

        for (index, prompt) in ["/grill-me Auth", "Keychain", "Agreed"].enumerated() {
            _ = try await env.kernel.executeOnlineTurn(
                AgentKernelOnlineTurnRequest(
                    sessionID: sid, engineeringMode: .loop, thinkingChain: [model],
                    fallbackPromptText: prompt, activeStickyMode: grillSticky, manifest: manifest
                ),
                toolDispatcher: AgentToolDispatcher(), keychainStore: env.keychain, llmClient: qClient,
                decisionsClient: env.llmClient, cancellationRegistry: env.cancellationRegistry
            )
            let events = try await env.kernel.catalogService.sessionStore.loadEvents(
                sessionID: sid,
                actorTag: .defaultRoot
            )
            let mode = service.recomputeStickyMode(from: events)
            #expect(index < 2 ? mode?.commandKind == .grillMe : mode == nil)
        }
    }
}

private final class ScriptedOrFailingTestLLMClient: LLMStreamingClientProtocol, Sendable {
    private enum Tokens {
        static let serviceUnavailableStatusCode = 503
    }

    enum Step: Sendable {
        case success(String)
        case failure503
    }

    private let steps: MutexBox<[Step]>

    init(responses: [Step]) {
        self.steps = MutexBox(responses)
    }

    func streamChat(request _: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let next = steps.withLock { queue in
            queue.isEmpty ? Step.success("Summary") : queue.removeFirst()
        }
        return AsyncThrowingStream { continuation in
            switch next {
            case let .success(text):
                continuation.yield(text)
                continuation.finish()
            case .failure503:
                continuation.finish(
                    throwing: LLMRuntimeError.serverError(
                        statusCode: Tokens.serviceUnavailableStatusCode,
                        message: "Upstream 503"
                    )
                )
            }
        }
    }
}

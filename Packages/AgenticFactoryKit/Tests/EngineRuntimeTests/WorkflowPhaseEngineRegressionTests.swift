// ABOUTME: EngineRuntimeTests/WorkflowPhaseEngineRegressionTests.swift
// ROLE: Регрессионные тесты инвариантов KV-кэша, запрета обхода фаз, перехвата skip advance_phase и ролевого Output Gate.
// BOUNDARIES: Изолированные in-memory моки без сети, GUI и обхода политик качества.
// CONTEXT: Гарантирует производственную надёжность детерминированного фазового конвейера в AgentReActLoopRunner.

import CommonFoundation
import Domain
import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("Workflow Phase Engine Production Regressions")
struct WorkflowPhaseEngineRegressionTests {
    private final class ScriptedClient: LLMStreamingClientProtocol, Sendable {
        private let steps: MutexBox<[[LLMStreamEvent]]>
        let capturedRequests = MutexBox<[LLMChatRequest]>([])

        init(_ steps: [[LLMStreamEvent]]) {
            self.steps = MutexBox(steps)
        }

        func streamChat(request _: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
            capturedRequests.withLock { $0.append(request) }
            let events = steps.withLock { queue in
                queue.isEmpty ? [] : queue.removeFirst()
            }
            return AsyncThrowingStream { continuation in
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            }
        }
    }

    private func makeWorkspace(roleSlug: String) throws -> (url: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-reg-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL,
            isWorkspaceTrusted: true
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: AgentInstanceID(roleSlug: roleSlug, ordinal: 1),
            workspaceAuthority: authority
        )
        return (rootURL, context)
    }

    private func makeModelAndKeychain() throws -> (model: LLMModelDescriptor, keychain: InMemoryTestKeychainStore) {
        let keychain = InMemoryTestKeychainStore()
        let model = LLMModelDescriptor(id: UUID(), title: "Test", provider: "openai", modelIdentifier: "gpt-4o")
        try keychain.saveAPIKey("sk-reg-test", forModelID: model.id)
        return (model, keychain)
    }

    @Test
    func `SystemPrompt остаётся неизменным между фазами (KV-cache), а complete_handoff завершает цикл без лишнего вызова LLM`(
    ) async throws {
        let (rootURL, context) = try makeWorkspace(roleSlug: "explorer")
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let (model, keychain) = try makeModelAndKeychain()

        let client = ScriptedClient([
            [.toolCall(AgentToolCall(
                id: "adv-1",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"handoff","reason":"Scan done"}"#
            )), .usage(.zero)],
            [.toolCall(AgentToolCall(
                id: "hof-1",
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsJSON: #"{"status":"completed","headline":"Found","summary":"Map ready","exact_anchors":[{"path":"README.md","start_line":1,"end_line":5}]}"#
            )), .usage(.zero)],
            [.textDelta("Should never be invoked after complete_handoff"), .usage(.zero)]
        ])

        let blackboard = SessionHandoffBlackboard()
        let dispatcher = AgentToolDispatcher(
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            squadOptions: SquadToolDispatcherOptions(handoffBlackboard: blackboard)
        )
        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: client,
            toolDispatcher: dispatcher,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let baseSystemPrompt = "STATIC_SYSTEM_PROMPT_PREFIX"
        let outcome = await runner.run(
            actorTag: context.actorTag,
            initialMessages: [LLMChatMessage(role: .user, content: "Explore repo")],
            chains: AgentReActLoopRunner.LoopModelChains(
                thinkingChain: [model],
                executionChain: [model],
                systemPrompt: baseSystemPrompt
            ),
            toolContext: context,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in }
            )
        )

        if case .failed = outcome {
            Issue.record("Expected succeeded outcome after valid complete_handoff")
        }
        let requests = client.capturedRequests.withLock { $0 }
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { $0.systemPrompt == baseSystemPrompt })
        #expect(requests[0].messages.contains { $0.content.contains(#"phase="scan""#) })
        #expect(requests[1].messages.contains { $0.content.contains(#"phase="handoff""#) })
    }

    @Test
    func `Преждевременный текстовый выход без toolCalls отклоняется с самоисправлением и эскалирует при повторе`(
    ) async throws {
        let (rootURL, context) = try makeWorkspace(roleSlug: "explorer")
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let (model, keychain) = try makeModelAndKeychain()

        let client = ScriptedClient([
            [.textDelta("Bypass 1"), .usage(.zero)],
            [.textDelta("Bypass 2"), .usage(.zero)],
            [.textDelta("Bypass 3"), .usage(.zero)]
        ])
        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: client,
            toolDispatcher: AgentToolDispatcher(),
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let outcome = await runner.run(
            actorTag: context.actorTag,
            initialMessages: [LLMChatMessage(role: .user, content: "Explore")],
            chains: AgentReActLoopRunner.LoopModelChains(thinkingChain: [model], executionChain: [model]),
            toolContext: context,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in }
            )
        )

        if case let .failed(errorMessage) = outcome {
            #expect(errorMessage.contains(AgentToolTokens.executionArchitecturalBlockerPrefix))
        } else {
            Issue.record("Expected escalation when workflow agent repeatedly exits with plain text")
        }
        let requests = client.capturedRequests.withLock { $0 }
        #expect(requests.count == 3)
        #expect(requests[1].messages.contains { $0.content.contains("complete_handoff") })
    }

    @Test
    func `Попытка пропустить фазу через advance_phase перехватывается как isError с точной причиной`() async throws {
        let (rootURL, context) = try makeWorkspace(roleSlug: "implementer")
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let (model, keychain) = try makeModelAndKeychain()

        let skipCall = AgentToolCall(
            id: "skip-1",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"target_phase":"handoff","reason":"Skip everything"}"#
        )
        let client = ScriptedClient([
            [.toolCall(skipCall), .usage(.zero)],
            [.toolCall(skipCall), .usage(.zero)],
            [.toolCall(skipCall), .usage(.zero)]
        ])
        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: client,
            toolDispatcher: AgentToolDispatcher(),
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let outcome = await runner.run(
            actorTag: context.actorTag,
            initialMessages: [LLMChatMessage(role: .user, content: "Build feature")],
            chains: AgentReActLoopRunner.LoopModelChains(thinkingChain: [model], executionChain: [model]),
            toolContext: context,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in }
            )
        )

        if case let .failed(errorMessage) = outcome {
            #expect(errorMessage.contains("mutate"))
        } else {
            Issue.record("Expected escalation on repeated phase skip")
        }
        let secondRequest = try #require(client.capturedRequests.withLock { $0.dropFirst().first })
        let toolFeedback = secondRequest.messages.first { $0.toolCallID == "skip-1" }?.content ?? ""
        #expect(toolFeedback.contains("Cannot skip workflow phases"))
        #expect(!toolFeedback.contains("Phase advance requested"))
    }

    @Test
    func `Output Gate допускает Docs без run_command, отвергает отрицание проверки и принимает passed`() async throws {
        let (rootURL, docsContext) = try makeWorkspace(roleSlug: "docs")
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let blackboard = SessionHandoffBlackboard()
        let dispatcher = AgentToolDispatcher(
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            squadOptions: SquadToolDispatcherOptions(handoffBlackboard: blackboard)
        )

        let docsHandoff = AgentToolCall(
            id: "docs-1",
            toolName: AgentToolTokens.completeHandoffToolName,
            argumentsJSON: #"{"status":"completed","headline":"Updated README","summary":"Synced module docs and links.","exact_anchors":[{"path":"README.md","start_line":1,"end_line":20}]}"#
        )
        let docsResult = await dispatcher.dispatch(call: docsHandoff, context: docsContext)
        #expect(docsResult.result.isError == false)

        let implementerContext = AgentToolExecutionContext(
            sessionID: docsContext.sessionID,
            actorTag: AgentInstanceID(roleSlug: "implementer", ordinal: 1),
            workspaceAuthority: docsContext.workspaceAuthority,
            workflowVerificationState: .notApplicable
        )
        let negatedHandoff = AgentToolCall(
            id: "imp-neg",
            toolName: AgentToolTokens.completeHandoffToolName,
            argumentsJSON: #"{"status":"completed","headline":"Done","summary":"I did not run tests because of time.","exact_anchors":[{"path":"Sources/A.swift","start_line":1,"end_line":5}]}"#
        )
        let negatedResult = await dispatcher.dispatch(call: negatedHandoff, context: implementerContext)
        #expect(negatedResult.result.isError == true)

        let passedContext = implementerContext.withWorkflowVerificationState(.passed)
        let passedResult = await dispatcher.dispatch(call: negatedHandoff, context: passedContext)
        #expect(passedResult.result.isError == false)
    }

    @Test
    func `WorkflowPreActionRunner извлекает ID прикреплённых #H-N из начального брифа`() {
        let messages = [
            LLMChatMessage(
                role: .user,
                content: #"<inbound_handoff id="H-1" from="architect-1">plan</inbound_handoff> and <inbound_handoff id="H-2" from="explorer-1">map</inbound_handoff>"#
            )
        ]
        let summary = WorkflowPreActionRunner.extractInboundHandoffSummary(from: messages)
        #expect(summary?.contains("H-1") == true)
        #expect(summary?.contains("H-2") == true)
        #expect(WorkflowPreActionRunner.extractInboundHandoffSummary(from: []) == nil)
    }
}

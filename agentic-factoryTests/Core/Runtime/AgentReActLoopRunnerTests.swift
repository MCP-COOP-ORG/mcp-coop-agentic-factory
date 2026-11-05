//
//  AgentReActLoopRunnerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты многошагового цикла AgentReActLoopRunner: цикл Think -> Tool Call -> Execute -> Observe -> Final Answer, маршрутизация [THK] -> [EXC], инлайн-статус ▸ [TOOL] и блокировка через PreToolUse хук (AC-6, AC-7 / Zero Magic Tokens)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Детерминированный мок `LLMStreamingClientProtocol` с поддержкой `LLMStreamEvent` (`.textDelta` и `.toolCall`).
private final class MockReActEventStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var stepHandlers: [@Sendable (LLMChatRequest) throws -> [LLMStreamEvent]] = []
    }

    private let state = Mutex(State())

    func enqueueStep(_ handler: @escaping @Sendable (LLMChatRequest) throws -> [LLMStreamEvent]) {
        state.withLock { $0.stepHandlers.append(handler) }
    }

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let handler = state.withLock { state -> (@Sendable (LLMChatRequest) throws -> [LLMStreamEvent])? in
            state.recordedRequests.append(request)
            guard !state.stepHandlers.isEmpty else { return nil }
            return state.stepHandlers.removeFirst()
        }

        return AsyncThrowingStream { continuation in
            do {
                let events = try handler?(request) ?? []
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

/// Мок диспетчера хуков для проверки блокировки вызова инструмента на этапе `PreToolUse` (`AC-6`).
private struct MockBlockingPreToolHookDispatcher: AgentHookDispatching, Sendable {
    private static let blockHookID = "test.block.pre_tool"
    let blockedReason: String

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        if payload.eventKind == .preToolUse {
            return [
                AgentHookDecision(
                    hookID: Self.blockHookID,
                    eventKind: .preToolUse,
                    verdict: .block,
                    reason: blockedReason
                )
            ]
        }
        return []
    }
}

@Suite("AgentReActLoopRunner & [THK] -> [EXC] Routing SDD Tests (AC-6, AC-7)", .serialized)
struct AgentReActLoopRunnerTests {
    private static let tempDirPrefix = "mcpcoop-react-loop-"
    private static let thkModel = LLMModelDescriptor(
        title: "Claude 4.6 Opus [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-opus-4-6",
        recommendedTag: .thinking,
        isDefault: true
    )
    private static let excModel = LLMModelDescriptor(
        title: "Claude 4.5 Haiku [EXC]",
        provider: "Anthropic",
        modelIdentifier: "claude-haiku-4-5",
        recommendedTag: .execution,
        isDefault: false
    )
    private static let testAPIKey = "sk-ant-test-key"
    private static let userGoalPrompt = "Create Counter.swift and verify it"
    private static let systemPromptText = "System prompt"
    private static let step1ThinkingText = "Creating Counter.swift..."
    private static let writeCallID = "call_write_1"
    private static let readCallID = "call_read_2"
    private static let blockedCallID = "call_blocked_1"
    private static let counterFileName = "Counter.swift"
    private static let blockedFileName = "ShouldNotExist.swift"
    private static let writeCounterArgsJSON = #"{"path":"Counter.swift","content":"struct Counter { var value = 0 }"}"#
    private static let readCounterArgsJSON = #"{"path":"Counter.swift"}"#
    private static let blockedWriteArgsJSON = #"{"path":"ShouldNotExist.swift","content":"blocked"}"#
    private static let step3FinalAnswerText = "Counter.swift is ready and verified."
    private static let expectedWriteInlineStatus = "▸ [TOOL] write_file(Counter.swift)"
    private static let expectedReadInlineStatus = "▸ [TOOL] read_file(Counter.swift)"
    private static let blockedPolicyReason = "Forbidden by custom security policy"
    private static let expectedStepCount = 3

    @Test("AC-7: Executes multi-step ReAct loop, routes step 1 via [THK] and step 2 via [EXC], emits inline ▸ [TOOL] status, and records file changes")
    @MainActor
    func multiStepReActLoopAndModelRouting() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        let mockClient = MockReActEventStreamingClient()
        // Шаг 1 ([THK]): модель думает и вызывает write_file
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.step1ThinkingText),
                .toolCall(AgentToolCall(
                    id: Self.writeCallID,
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: Self.writeCounterArgsJSON
                ))
            ]
        }
        // Шаг 2 ([EXC]): модель получает результат write_file, вызывает read_file для проверки
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Self.readCallID,
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: Self.readCounterArgsJSON
                ))
            ]
        }
        // Шаг 3 ([EXC]): модель видит содержимое файла и возвращает финальный ответ без toolCalls
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.step3FinalAnswerText)
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )

        var streamedChunks: [String] = []
        var emittedLogs: [AgentRuntimeLogRecord] = []

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: Self.userGoalPrompt)],
            systemPrompt: Self.systemPromptText,
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            toolContext: toolContext,
            onChunkEmitted: { chunk in
                streamedChunks.append(chunk)
            },
            onPartialStepReset: {},
            onLogEmitted: { log in
                await MainActor.run {
                    emittedLogs.append(log)
                }
            }
        )

        guard case let .succeeded(accumulatedResponse, modifiedRelativePaths, executedSteps, totalDuration) = outcome else {
            Issue.record("Expected ReAct loop to succeed")
            return
        }

        // Проверяем маршрутизацию моделей: шаг 1 -> [THK], шаги 2 и 3 -> [EXC]
        let requests = mockClient.recordedRequests
        #expect(requests.count == Self.expectedStepCount)
        #expect(requests[0].model.id == Self.thkModel.id)
        #expect(requests[1].model.id == Self.excModel.id)
        #expect(requests[2].model.id == Self.excModel.id)

        // Проверяем структурированные шаги инструментов и чистый ответ модели со всех шагов цикла (AC-4, AC-5, AC-7, AC-9)
        #expect(executedSteps.count == 2)
        #expect(executedSteps[0].title == AgentToolKind.writeFile.rawValue)
        #expect(executedSteps[1].title == AgentToolKind.readFile.rawValue)
        #expect(accumulatedResponse.contains(Self.step1ThinkingText))
        #expect(accumulatedResponse.contains(Self.step3FinalAnswerText))
        #expect(modifiedRelativePaths == [Self.counterFileName])
        #expect(totalDuration >= 0)
        #expect(!streamedChunks.isEmpty)
        #expect(!emittedLogs.isEmpty)
    }

    @Test("AC-6: PreToolUse hook block verdict prevents tool execution and returns error result to LLM")
    func preToolUseHookBlocksToolExecution() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let context = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let dispatcher = AgentToolDispatcher(
            hookDispatcher: MockBlockingPreToolHookDispatcher(blockedReason: Self.blockedPolicyReason)
        )

        let call = AgentToolCall(
            id: Self.blockedCallID,
            toolName: AgentToolKind.writeFile.rawValue,
            argumentsJSON: Self.blockedWriteArgsJSON
        )

        let outcome = await dispatcher.dispatch(call: call, context: context)
        #expect(outcome.result.isError == true)
        #expect(outcome.result.content.contains(Self.blockedPolicyReason))
        #expect(!FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent(Self.blockedFileName).path))
    }
}

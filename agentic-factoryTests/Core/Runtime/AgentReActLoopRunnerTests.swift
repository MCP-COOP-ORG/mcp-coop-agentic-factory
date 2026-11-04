//
//  AgentReActLoopRunnerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты многошагового цикла AgentReActLoopRunner: цикл Think -> Tool Call -> Execute -> Observe -> Final Answer, маршрутизация [THK] -> [EXC], инлайн-статус ▸ [TOOL] и блокировка через PreToolUse хук (AC-6, AC-7)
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
    let blockedReason: String

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        if payload.eventKind == .preToolUse {
            return [
                AgentHookDecision(
                    hookID: "test.block.pre_tool",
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

    @Test("AC-7: Executes multi-step ReAct loop, routes step 1 via [THK] and step 2 via [EXC], emits inline ▸ [TOOL] status, and records file changes")
    @MainActor
    func multiStepReActLoopAndModelRouting() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        let mockClient = MockReActEventStreamingClient()
        // Шаг 1 ([THK]): модель думает и вызывает write_file
        mockClient.enqueueStep { _ in
            [
                .textDelta("Creating Counter.swift..."),
                .toolCall(AgentToolCall(
                    id: "call_write_1",
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: #"{"path":"Counter.swift","content":"struct Counter { var value = 0 }"}"#
                ))
            ]
        }
        // Шаг 2 ([EXC]): модель получает результат write_file, вызывает read_file для проверки
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: "call_read_2",
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: #"{"path":"Counter.swift"}"#
                ))
            ]
        }
        // Шаг 3 ([EXC]): модель видит содержимое файла и возвращает финальный ответ без toolCalls
        mockClient.enqueueStep { _ in
            [
                .textDelta("Counter.swift is ready and verified.")
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )
        let toolContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority
        )

        var streamedChunks: [String] = []
        var emittedLogs: [AgentRuntimeLogRecord] = []

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: "Create Counter.swift and verify it")],
            systemPrompt: "System prompt",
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

        guard case let .succeeded(accumulatedResponse, modifiedRelativePaths) = outcome else {
            Issue.record("Expected ReAct loop to succeed")
            return
        }

        // Проверяем маршрутизацию моделей: шаг 1 -> [THK], шаги 2 и 3 -> [EXC]
        let requests = mockClient.recordedRequests
        #expect(requests.count == 3)
        #expect(requests[0].model.id == Self.thkModel.id)
        #expect(requests[1].model.id == Self.excModel.id)
        #expect(requests[2].model.id == Self.excModel.id)

        // Проверяем инлайн-статус ▸ [TOOL] в потоке ответа и список изменённых файлов
        #expect(accumulatedResponse.contains("▸ [TOOL] write_file(Counter.swift)"))
        #expect(accumulatedResponse.contains("▸ [TOOL] read_file(Counter.swift)"))
        #expect(accumulatedResponse.contains("Counter.swift is ready and verified."))
        #expect(modifiedRelativePaths == ["Counter.swift"])
        #expect(!streamedChunks.isEmpty)
        #expect(!emittedLogs.isEmpty)
    }

    @Test("AC-6: PreToolUse hook block verdict prevents tool execution and returns error result to LLM")
    func preToolUseHookBlocksToolExecution() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let dispatcher = AgentToolDispatcher(
            hookDispatcher: MockBlockingPreToolHookDispatcher(blockedReason: "Forbidden by custom security policy")
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority
        )

        let call = AgentToolCall(
            id: "call_blocked_1",
            toolName: AgentToolKind.writeFile.rawValue,
            argumentsJSON: #"{"path":"ShouldNotExist.swift","content":"blocked"}"#
        )

        let outcome = await dispatcher.dispatch(call: call, context: context)
        #expect(outcome.result.isError == true)
        #expect(outcome.result.content.contains("Forbidden by custom security policy"))
        #expect(!FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent("ShouldNotExist.swift").path))
    }
}

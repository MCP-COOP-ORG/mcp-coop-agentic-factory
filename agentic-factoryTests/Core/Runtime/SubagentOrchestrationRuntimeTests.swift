//
//  SubagentOrchestrationRuntimeTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты конкурентного ядра оркестрации саб-агентов: параллельный Fan-Out (AC-4), тёплая память Standby / reset_context / Sleep / <subagent_memory_footprint> (AC-6, AC-11) и гранулярный/каскадный Stop (AC-3) (Swift 6 Strict Concurrency / Zero Magic)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Общие потокобезопасные барьеры, моки и фабрика окружения (Swift 6 Sendable)

/// Актор-барьер для детерминированной проверки истинного параллелизма `withTaskGroup` без тайминговых гонок (`AC-4`).
actor SubagentParallelFanOutBarrier {
    private var currentInFlight: Int = 0
    private(set) var maxInFlight: Int = 0
    private let targetCount: Int
    private var continuations: [CheckedContinuation<Void, Never>] = []

    init(targetCount: Int) {
        self.targetCount = targetCount
    }

    func enterAndAwaitPeers() async {
        currentInFlight += 1
        maxInFlight = max(maxInFlight, currentInFlight)
        if currentInFlight >= targetCount {
            let waiting = continuations
            continuations.removeAll()
            for continuation in waiting {
                continuation.resume()
            }
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            continuations.append(continuation)
        }
    }

    func leave() {
        currentInFlight = max(0, currentInFlight - 1)
    }
}

/// Актор синхронизации для детерминированного теста точечного `Stop` одного работающего саб-агента при параллельной работе соседа (`AC-3`).
actor SubagentGranularStopGate {
    private var workingSubagents: Set<String> = []
    private var bothWorkingContinuations: [CheckedContinuation<Void, Never>] = []
    private var releaseSiblingContinuation: CheckedContinuation<Void, Never>?
    private var isSiblingReleased: Bool = false

    func markSubagentWorking(_ roleMarker: String, expectedTotal: Int) {
        workingSubagents.insert(roleMarker)
        if workingSubagents.count >= expectedTotal {
            let waiters = bothWorkingContinuations
            bothWorkingContinuations.removeAll()
            for waiter in waiters {
                waiter.resume()
            }
        }
    }

    func waitUntilBothWorking(expectedTotal: Int) async {
        if workingSubagents.count >= expectedTotal { return }
        await withCheckedContinuation { continuation in
            bothWorkingContinuations.append(continuation)
        }
    }

    func waitForSiblingRelease() async {
        if isSiblingReleased { return }
        await withCheckedContinuation { continuation in
            releaseSiblingContinuation = continuation
        }
    }

    func releaseSibling() {
        isSiblingReleased = true
        releaseSiblingContinuation?.resume()
        releaseSiblingContinuation = nil
    }
}

/// Неизолированный потоковый мок `LLMStreamingClientProtocol` с маршрутизацией по ролям (`[MA]`, `Explorer`, `Implementer`, `Reviewer`).
nonisolated final class MockSubagentRoutingStreamingClient: LLMStreamingClientProtocol, Sendable {
    typealias StepHandler = @Sendable (LLMChatRequest) async throws -> [LLMStreamEvent]

    enum RoleBucket: String, Sendable {
        case main = "main"
        case explorer = "explorer"
        case implementer = "implementer"
        case reviewer = "reviewer"
    }

    struct State: Sendable {
        var handlersByBucket: [RoleBucket: [StepHandler]] = [:]
        var recordedByBucket: [RoleBucket: [LLMChatRequest]] = [:]
    }

    static let explorerMarker = "[EXP]"
    static let implementerMarker = "[IMP]"
    static let reviewerMarker = "[REV]"

    private let state = Mutex(State())

    func enqueue(_ bucket: RoleBucket, handler: @escaping StepHandler) {
        state.withLock { $0.handlersByBucket[bucket, default: []].append(handler) }
    }

    func recordedRequests(for bucket: RoleBucket) -> [LLMChatRequest] {
        state.withLock { $0.recordedByBucket[bucket] ?? [] }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let bucket = Self.resolveBucket(for: request)
        let handler = state.withLock { lockedState -> StepHandler? in
            lockedState.recordedByBucket[bucket, default: []].append(request)
            guard var queue = lockedState.handlersByBucket[bucket], !queue.isEmpty else {
                return nil
            }
            let next = queue.removeFirst()
            lockedState.handlersByBucket[bucket] = queue
            return next
        }

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let events = try await handler?(request) ?? []
                    try Task.checkCancellation()
                    for event in events {
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func resolveBucket(for request: LLMChatRequest) -> RoleBucket {
        if request.tools.contains(where: { $0.name == AgentToolTokens.delegateSubagentToolName }) {
            return .main
        }
        let joinedMessages = request.messages.map(\.content).joined(separator: AgentToolTokens.newlineString)
        if joinedMessages.contains(explorerMarker) { return .explorer }
        if joinedMessages.contains(implementerMarker) { return .implementer }
        if joinedMessages.contains(reviewerMarker) { return .reviewer }
        return .explorer
    }
}

// MARK: - Набор тестов конкурентной оркестрации, памяти Standby/Sleep и гранулярного Stop (AC-3, AC-4, AC-6, AC-11)

@Suite("Subagent Concurrent Orchestration, Standby Memory & Stop Tests (AC-3, AC-4, AC-6, AC-11)", .serialized)
struct SubagentOrchestrationRuntimeTests {
    private enum Tokens {
        static let expSlug = "explorer"
        static let revSlug = "reviewer"
        static let expCallID = "call_delegate_exp_1"
        static let revCallID = "call_delegate_rev_2"
        static let readCallID = "call_sub_read_1"
        static let fanOutPrompt = "Run parallel architecture exploration and security review"
        static let expReport = "Explorer mapped Core/Runtime boundaries."
        static let revReport = "Reviewer verified zero Seatbelt regressions."
        static let mainFinalSummary = "Synthesized parallel squad findings."
        static let engineRelPath = "Sources/Engine.swift"
        static let engineInitialContent = "struct Engine {\n    let version = 1\n}\n"
        static let alphaNodeID = "module:alpha"
        static let turn1Prompt = "Investigate Engine.swift"
        static let turn1SubagentReply = "Engine v1 analyzed in warm standby."
        static let turn2Prompt = "Ask Explorer follow-up without resetting memory"
        static let turn2SubagentReply = "Follow-up answered from warm context."
        static let turn3Prompt = "Delegate clean-slate task to Explorer"
        static let turn3SubagentReply = "Clean-slate report after reset_context."
        static let expectedParallelCount = 2
        static let longSleepSeconds = 30
        static let reorderDelayMilliseconds = 25
    }

    @Test("AC-4: Parallel delegate_subagent fan-out executes Explorer and Reviewer concurrently via withTaskGroup and preserves original tool call order")
    @MainActor
    func parallelFanOutExecutesConcurrentlyAndPreservesResultOrder() async throws {
        try await SubagentRuntimeTestHarness.withIsolatedCoordinator(engineeringMode: .graph) { coordinator, _, mockLLM, _ in
            _ = try await coordinator.startNewSession()
            let barrier = SubagentParallelFanOutBarrier(targetCount: Tokens.expectedParallelCount)

            let expArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.expSlug,
                objective: "\(MockSubagentRoutingStreamingClient.explorerMarker) Map runtime modules"
            )
            let revArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.revSlug,
                objective: "\(MockSubagentRoutingStreamingClient.reviewerMarker) Audit sandbox profile"
            )

            mockLLM.enqueue(.main) { _ in
                [
                    .toolCall(AgentToolCall(id: Tokens.expCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: expArgs)),
                    .toolCall(AgentToolCall(id: Tokens.revCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: revArgs))
                ]
            }
            mockLLM.enqueue(.explorer) { _ in
                await barrier.enterAndAwaitPeers()
                defer { Task { await barrier.leave() } }
                try await Task.sleep(for: .milliseconds(Tokens.reorderDelayMilliseconds))
                return [.textDelta(Tokens.expReport)]
            }
            mockLLM.enqueue(.reviewer) { _ in
                await barrier.enterAndAwaitPeers()
                defer { Task { await barrier.leave() } }
                return [.textDelta(Tokens.revReport)]
            }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt(Tokens.fanOutPrompt)

            #expect(await barrier.maxInFlight == Tokens.expectedParallelCount)

            let mainRequests = mockLLM.recordedRequests(for: .main)
            #expect(mainRequests.count == 2)
            let delegateResults = mainRequests[1].messages.filter {
                $0.toolName == AgentToolTokens.delegateSubagentToolName
            }
            #expect(delegateResults.count == Tokens.expectedParallelCount)
            #expect(delegateResults[0].toolCallID == Tokens.expCallID)
            #expect(delegateResults[1].toolCallID == Tokens.revCallID)
            #expect(delegateResults[0].content.contains(Tokens.expReport))
            #expect(delegateResults[0].content.contains(AgentToolTokens.subagentMemoryFootprintOpenTag))
            #expect(delegateResults[1].content.contains(Tokens.revReport))
            #expect(coordinator.subagentLifecycleStates[.subAgent(index: 1)] == .standby)
            #expect(coordinator.subagentLifecycleStates[.subAgent(index: 3)] == .standby)
        }
    }

    @Test("AC-6 & AC-11: Subagent preserves warm Standby history across wakeups, slices history and caches on reset_context or Sleep, and emits 3-line <subagent_memory_footprint>")
    @MainActor
    func warmStandbyMemoryResetContextSleepAndFootprint() async throws {
        try await SubagentRuntimeTestHarness.withIsolatedCoordinator(engineeringMode: .loop) { coordinator, kernel, mockLLM, _ in
            let authority = try await coordinator.startNewSession()
            let engineURL = authority.rootDirectoryURL.appendingPathComponent(Tokens.engineRelPath)
            try FileManager.default.createDirectory(at: engineURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Tokens.engineInitialContent.utf8).write(to: engineURL)

            let explorerTag = AgentActorTag.subAgent(index: 1)
            #expect(coordinator.subagentLifecycleStates[explorerTag] == .sleeping)
            #expect(coordinator.subagentWorkingContexts[explorerTag] == .empty)

            var observedStates: [SubagentLifecycleState] = []
            coordinator.onSubagentStatesDidChange = { states in
                if let state = states[explorerTag], observedStates.last != state {
                    observedStates.append(state)
                }
            }

            let turn1Args = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.expSlug,
                objective: "\(MockSubagentRoutingStreamingClient.explorerMarker) \(Tokens.turn1Prompt)",
                targetNodes: [Tokens.alphaNodeID],
                resetContext: false
            )
            let readArgs = #"{"path":"\#(Tokens.engineRelPath)"}"#
            mockLLM.enqueue(.main) { _ in
                [.toolCall(AgentToolCall(id: Tokens.expCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: turn1Args))]
            }
            mockLLM.enqueue(.explorer) { _ in
                [.toolCall(AgentToolCall(id: Tokens.readCallID, toolName: AgentToolKind.readFile.rawValue, argumentsJSON: readArgs))]
            }
            mockLLM.enqueue(.explorer) { _ in
                [.textDelta(Tokens.turn1SubagentReply), .usage(LLMTokenUsage(inputTokens: 120, outputTokens: 40))]
            }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt(Tokens.turn1Prompt)

            #expect(observedStates.contains(.working))
            #expect(coordinator.subagentLifecycleStates[explorerTag] == .standby)

            let turn1ToolMsg = try #require(mockLLM.recordedRequests(for: .main)[1].messages.first { $0.toolCallID == Tokens.expCallID })
            #expect(turn1ToolMsg.content.contains(AgentToolTokens.subagentMemoryFootprintOpenTag))
            #expect(turn1ToolMsg.content.contains(AgentToolTokens.subagentMemoryFootprintCloseTag))
            #expect(turn1ToolMsg.content.contains("\(AgentToolTokens.subagentFootprintStateSeparator)\(SubagentLifecycleState.standby.rawValue)"))
            #expect(turn1ToolMsg.content.contains("\(AgentToolTokens.subagentFootprintContextNodesPrefix)\(Tokens.alphaNodeID)"))
            #expect(turn1ToolMsg.content.contains("\(Tokens.engineRelPath)\(AgentToolTokens.subagentFootprintReadSuffix)"))

            // Повторное пробуждение (reset_context: false) сохраняет историю Хода 1
            let turn2Args = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.expSlug,
                objective: "\(MockSubagentRoutingStreamingClient.explorerMarker) \(Tokens.turn2Prompt)",
                resetContext: false
            )
            mockLLM.enqueue(.main) { _ in
                [.toolCall(AgentToolCall(id: Tokens.expCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: turn2Args))]
            }
            mockLLM.enqueue(.explorer) { _ in [.textDelta(Tokens.turn2SubagentReply)] }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt(Tokens.turn2Prompt)

            let turn2ExplorerReq = try #require(mockLLM.recordedRequests(for: .explorer).last)
            #expect(turn2ExplorerReq.messages.count >= 3)
            #expect(turn2ExplorerReq.messages.contains { $0.content.contains(Tokens.turn1SubagentReply) })

            // Пробуждение с reset_context: true отсекает прошлую историю и не затирает кэш [MA]
            let turn3Args = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.expSlug,
                objective: "\(MockSubagentRoutingStreamingClient.explorerMarker) \(Tokens.turn3Prompt)",
                resetContext: true
            )
            mockLLM.enqueue(.main) { _ in
                [.toolCall(AgentToolCall(id: Tokens.expCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: turn3Args))]
            }
            mockLLM.enqueue(.explorer) { _ in [.textDelta(Tokens.turn3SubagentReply)] }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt(Tokens.turn3Prompt)

            let turn3ExplorerReq = try #require(mockLLM.recordedRequests(for: .explorer).last)
            #expect(turn3ExplorerReq.messages.count == 1)
            #expect(!turn3ExplorerReq.messages[0].content.contains(Tokens.turn1SubagentReply))
            #expect(kernel.promptCacheCoordinator.hasHotWindow(sessionID: authority.sessionID, actorTag: .mainAgent, moduleKind: .thinking))

            // Ручной putSubagentToSleep переводит в Sleep, очищает Context (0) и Telemetry (0)
            await coordinator.putSubagentToSleep(explorerTag)
            #expect(coordinator.subagentLifecycleStates[explorerTag] == .sleeping)
            #expect(coordinator.subagentWorkingContexts[explorerTag] == .empty)
            #expect(!kernel.promptCacheCoordinator.hasHotWindow(sessionID: authority.sessionID, actorTag: explorerTag, moduleKind: .execution))
            let postSleepMessages = try await kernel.catalogService.loadActiveLLMConversationMessages(
                sessionID: authority.sessionID,
                actorTag: explorerTag,
                artifactStore: kernel.artifactStore
            )
            #expect(postSleepMessages.isEmpty)
            let telemetryByAgent = await kernel.loadSessionTelemetrySnapshots(sessionID: authority.sessionID, agents: [explorerTag])
            let explorerTurns = telemetryByAgent[explorerTag]?.turns ?? []
            #expect(explorerTurns.isEmpty)
        }
    }

    @Test("AC-3: Granular stopAgent cancels only target subagent returning [Subagent stopped by user] while sibling completes, and main stop cascades")
    @MainActor
    func granularStopCancelsOnlyTargetSubagentAndMainStopCascades() async throws {
        try await SubagentRuntimeTestHarness.withIsolatedCoordinator(engineeringMode: .loop) { coordinator, _, mockLLM, _ in
            _ = try await coordinator.startNewSession()
            let gate = SubagentGranularStopGate()

            let expArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.expSlug,
                objective: "\(MockSubagentRoutingStreamingClient.explorerMarker) Long AST scan"
            )
            let revArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.revSlug,
                objective: "\(MockSubagentRoutingStreamingClient.reviewerMarker) Parallel review"
            )

            mockLLM.enqueue(.main) { _ in
                [
                    .toolCall(AgentToolCall(id: Tokens.expCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: expArgs)),
                    .toolCall(AgentToolCall(id: Tokens.revCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: revArgs))
                ]
            }
            mockLLM.enqueue(.explorer) { _ in
                await gate.markSubagentWorking(MockSubagentRoutingStreamingClient.explorerMarker, expectedTotal: Tokens.expectedParallelCount)
                try await Task.sleep(for: .seconds(Tokens.longSleepSeconds))
                return [.textDelta(Tokens.expReport)]
            }
            mockLLM.enqueue(.reviewer) { _ in
                await gate.markSubagentWorking(MockSubagentRoutingStreamingClient.reviewerMarker, expectedTotal: Tokens.expectedParallelCount)
                await gate.waitForSiblingRelease()
                return [.textDelta(Tokens.revReport)]
            }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            let mainTurnTask = Task { @MainActor in
                try await coordinator.submitPrompt(Tokens.fanOutPrompt)
            }
            await gate.waitUntilBothWorking(expectedTotal: Tokens.expectedParallelCount)
            coordinator.stopAgent(.subAgent(index: 1))
            await gate.releaseSibling()
            _ = try await mainTurnTask.value

            #expect(coordinator.subagentLifecycleStates[.subAgent(index: 1)] == .stopped)
            #expect(coordinator.subagentLifecycleStates[.subAgent(index: 3)] == .standby)

            let followUpMainReq = try #require(mockLLM.recordedRequests(for: .main).last)
            let expStoppedMsg = try #require(followUpMainReq.messages.first { $0.toolCallID == Tokens.expCallID })
            let revCompletedMsg = try #require(followUpMainReq.messages.first { $0.toolCallID == Tokens.revCallID })
            #expect(!expStoppedMsg.isToolError)
            #expect(expStoppedMsg.content.contains(AgentToolTokens.subagentStoppedByUserNotice))
            #expect(expStoppedMsg.content.contains("\(AgentToolTokens.subagentFootprintStateSeparator)\(SubagentLifecycleState.stopped.rawValue)"))
            #expect(revCompletedMsg.content.contains(Tokens.revReport))
        }

        let registry = AgentTurnCancellationRegistry()
        let sessionID = UUID()
        let cancelledTags = Mutex<Set<AgentActorTag>>([])
        let mainToken = registry.registerTurn(sessionID: sessionID, actorTag: .mainAgent) { _ = cancelledTags.withLock { $0.insert(.mainAgent) } }
        let sa1Token = registry.registerTurn(sessionID: sessionID, actorTag: .subAgent(index: 1)) { _ = cancelledTags.withLock { $0.insert(.subAgent(index: 1)) } }
        let sa2Token = registry.registerTurn(sessionID: sessionID, actorTag: .subAgent(index: 2)) { _ = cancelledTags.withLock { $0.insert(.subAgent(index: 2)) } }

        registry.cancelAgent(sessionID: sessionID, actorTag: .mainAgent)
        #expect(cancelledTags.withLock { $0 } == [.mainAgent, .subAgent(index: 1), .subAgent(index: 2)])
        #expect(registry.isTurnCancelled(sessionID: sessionID, actorTag: .mainAgent, tokenID: mainToken))
        #expect(registry.wasCascadedFromMain(sessionID: sessionID, actorTag: .subAgent(index: 1), tokenID: sa1Token))
        #expect(registry.wasCascadedFromMain(sessionID: sessionID, actorTag: .subAgent(index: 2), tokenID: sa2Token))
        #expect(registry.activeAgents(in: sessionID).isEmpty)
    }
}

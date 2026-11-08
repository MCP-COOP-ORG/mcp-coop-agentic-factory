//
//  AgentCognitiveGraphRunnerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты когнитивного графа [THK] ⇄ [DEC] → [EXC], трёх изолированных веток памяти, синхронного Undo и компилятора SystemHarness (SDD AC-1..AC-10 / Clean Code / DRY / Zero Magic)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Детерминированный мок `LLMStreamingClientProtocol` для тестирования переходов узлов когнитивного графа (`AC-1..AC-7`).
private final class MockCognitiveEventStreamingClient: LLMStreamingClientProtocol, Sendable {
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

@Suite("AgentCognitiveGraphRunner & 3-Branch Memory SDD Tests (AC-1..AC-10)", .serialized)
struct AgentCognitiveGraphRunnerTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-cognitive-graph-"
        static let testAPIKey = "sk-test-key"
        static let thkModelTitle = "Claude 3.7 Sonnet [THK]"
        static let decModelTitle = "Claude 3.7 Sonnet [DEC]"
        static let excModelTitle = "Claude 3.5 Sonnet [EXC]"
        static let thkModelID = "claude-3-7-sonnet-thk"
        static let decModelID = "claude-3-7-sonnet-dec"
        static let excModelID = "claude-3-5-sonnet-exc"
        static let testProvider = "Anthropic"

        static let userGoal = "Design and implement the caching layer"
        static let thkStep1Text = "Consulting decision arbitrator on cache policy..."
        static let decQuestion = "Should cache be in-memory or on-disk?"
        static let decOptions = "in-memory, on-disk"
        static let decContext = "Low latency requirements"
        static let decCallID = "call_dec_1"
        static let decResolvedAnswer = "Use in-memory cache with NSCache for zero I/O latency."
        static let thkFinalAfterDecision = "Proceeding with in-memory cache as resolved by [DEC]."

        static let decEscalateQuestion = "Which remote storage backend to configure?"
        static let decCallEscalateID = "call_dec_2"
        static let decEscalateUserQuestion = "Do you want S3 or Google Cloud Storage for remote backups?"

        static let excCallID = "call_exc_1"
        static let excTaskSpec = "Implement direct UI database access bypassing repository"
        static let excTargetFiles = "DatabaseView.swift"
        static let excBlockerSummary = "Direct database access from View violates Clean Architecture layer boundary."
        static let thkFinalAfterBlocker = "Refusing implementation due to reported architectural blocker."

        static let noModelsText = "Answering directly without cognitive delegation."
        static let undoSessionTitle = "Cognitive Undo Session"
        static let turn1UserPrompt = "First user turn"
        static let turn1DecQ = "Turn 1 Dec Question"
        static let turn1DecA = "Turn 1 Dec Answer"
        static let turn1ExcQ = "Turn 1 Exc Spec"
        static let turn1ExcA = "Turn 1 Exc Report"
        static let turn1Response = "Turn 1 agent response"
        static let turn2UserPrompt = "Second user turn to be undone"
        static let turn2DecQ = "Turn 2 Dec Question"
        static let turn2DecA = "Turn 2 Dec Answer"
        static let turn2ExcQ = "Turn 2 Exc Spec"
        static let turn2ExcA = "Turn 2 Exc Report"
        static let turn2Response = "Turn 2 agent response"

        static let skillID = "global:skill:swift-guidelines"
        static let skillTitle = "swift-guidelines"
        static let skillFileName = "SKILL.md"
        static let skillDescription = "Swift guidelines and best practices"
    }

    private static let thkModel = LLMModelDescriptor(
        title: Tokens.thkModelTitle,
        provider: Tokens.testProvider,
        modelIdentifier: Tokens.thkModelID,
        recommendedTag: .thinking,
        isDefault: true
    )
    private static let decModel = LLMModelDescriptor(
        title: Tokens.decModelTitle,
        provider: Tokens.testProvider,
        modelIdentifier: Tokens.decModelID,
        recommendedTag: .decision,
        isDefault: false
    )
    private static let excModel = LLMModelDescriptor(
        title: Tokens.excModelTitle,
        provider: Tokens.testProvider,
        modelIdentifier: Tokens.excModelID,
        recommendedTag: .execution,
        isDefault: false
    )

    private static func makeKeychain() throws -> InMemoryKeychainStore {
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Tokens.testAPIKey, forModelID: thkModel.id)
        try keychain.saveAPIKey(Tokens.testAPIKey, forModelID: decModel.id)
        try keychain.saveAPIKey(Tokens.testAPIKey, forModelID: excModel.id)
        return keychain
    }

    // MARK: - 1. Переход [THK] -> consult_decision -> [DEC] (RESOLVED) -> [THK]

    @Test("AC-1..AC-3: [THK] -> consult_decision -> [DEC] (RESOLVED) -> [THK] switches modules in sequence, records decision branch exchange, and steps show .succeeded")
    @MainActor
    func transitionThinkingToDecisionResolvedAndBack() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        // Шаг 1: [THK] вызывает consult_decision
        mockClient.enqueueStep { _ in
            let args = #"{"question":"\#(Tokens.decQuestion)","options":"\#(Tokens.decOptions)","context_summary":"\#(Tokens.decContext)"}"#
            return [
                .textDelta(Tokens.thkStep1Text),
                .toolCall(AgentToolCall(
                    id: Tokens.decCallID,
                    toolName: AgentCognitiveToolKind.consultDecision.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Шаг 2: [DEC] возвращает резолюцию RESOLVED
        mockClient.enqueueStep { _ in
            [
                .textDelta("\(AgentToolTokens.decisionResolvedPrefix) \(Tokens.decResolvedAnswer)")
            ]
        }
        // Шаг 3: [THK] получает ответ и даёт финальный ответ
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.thkFinalAfterDecision)
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient
        )

        let activeModules = Mutex<[AgentModelModuleKind]>([])
        let recordedBranches = Mutex<[(AgentModelModuleKind, String, String)]>([])

        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Thinking prompt",
            decisionSystemPrompt: "Decision prompt",
            executionSystemPrompt: "Execution prompt",
            thinkingChain: [Self.thkModel],
            decisionChain: [Self.decModel],
            executionChain: [Self.excModel]
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userGoal)],
            configuration: config,
            toolContext: toolContext,
            onActiveModuleChanged: { module in
                activeModules.withLock { $0.append(module) }
            },
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onBranchTurnRecorded: { module, req, resp in
                recordedBranches.withLock { $0.append((module, req, resp)) }
            }
        )

        guard case let .succeeded(accumulatedResponse, _, executedSteps, _) = outcome else {
            Issue.record("Expected cognitive graph turn to succeed")
            return
        }

        // 1. onActiveModuleChanged вызывается в последовательности [.thinking, .decision, .thinking]
        let observedModules = activeModules.withLock { $0 }
        #expect(observedModules == [.thinking, .decision, .thinking])

        // 2. onBranchTurnRecorded фиксирует обмен для .decision
        let branchExchanges = recordedBranches.withLock { $0 }
        #expect(branchExchanges.count == 1)
        #expect(branchExchanges[0].0 == .decision)
        #expect(branchExchanges[0].1.contains(Tokens.decQuestion))
        #expect(branchExchanges[0].2.contains(Tokens.decResolvedAnswer))

        // 3. executedSteps содержит шаг .cognitiveNode(.decision) со статусом .succeeded
        let decSteps = executedSteps.filter {
            if case .cognitiveNode(.decision) = $0.kind { return true }
            return false
        }
        #expect(decSteps.count == 1)
        #expect(decSteps[0].status == .succeeded)
        #expect(decSteps[0].title == AgentModelModuleKind.decision.bracketedBadge)

        // 4. Итоговый ответ содержит фразы [THK]
        #expect(accumulatedResponse.contains(Tokens.thkStep1Text))
        #expect(accumulatedResponse.contains(Tokens.thkFinalAfterDecision))

        // 5. Маршрутизация моделей проверена: 3 запроса к LLM
        #expect(mockClient.recordedRequests.count == 3)
        #expect(mockClient.recordedRequests[0].model.id == Self.thkModel.id)
        #expect(mockClient.recordedRequests[1].model.id == Self.decModel.id)
        #expect(mockClient.recordedRequests[2].model.id == Self.thkModel.id)
    }

    // MARK: - 2. Эскалация [THK] -> consult_decision -> [DEC] (ESCALATE_TO_USER)

    @Test("AC-3: [THK] -> consult_decision -> [DEC] (ESCALATE_TO_USER) immediately terminates graph and returns question to user")
    @MainActor
    func transitionDecisionEscalateToUserHaltsGraph() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        // Шаг 1: [THK] вызывает consult_decision
        mockClient.enqueueStep { _ in
            let args = #"{"question":"\#(Tokens.decEscalateQuestion)"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.decCallEscalateID,
                    toolName: AgentCognitiveToolKind.consultDecision.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Шаг 2: [DEC] эскалирует вопрос пользователю
        mockClient.enqueueStep { _ in
            [
                .textDelta("\(AgentToolTokens.decisionEscalateToUserPrefix) \(Tokens.decEscalateUserQuestion)")
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient
        )

        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Thinking prompt",
            decisionSystemPrompt: "Decision prompt",
            executionSystemPrompt: "Execution prompt",
            thinkingChain: [Self.thkModel],
            decisionChain: [Self.decModel],
            executionChain: [Self.excModel]
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userGoal)],
            configuration: config,
            toolContext: toolContext,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, _, executedSteps, _) = outcome else {
            Issue.record("Expected cognitive graph turn to succeed on escalation")
            return
        }

        // 1. Ход завершается немедленно и вопрос возвращается пользователю в accumulatedResponse
        #expect(accumulatedResponse.contains(Tokens.decEscalateUserQuestion))

        // 2. Ровно 2 запроса (граф остановлен без повторного цикла [THK])
        #expect(mockClient.recordedRequests.count == 2)

        // 3. Шаг .cognitiveNode(.decision) имеет статус .warning
        let decSteps = executedSteps.filter {
            if case .cognitiveNode(.decision) = $0.kind { return true }
            return false
        }
        #expect(decSteps.count == 1)
        #expect(decSteps[0].status == .warning)
    }

    // MARK: - 3. Делегирование [THK] -> delegate_execution -> [EXC] -> [THK] и ARCHITECTURAL_BLOCKER

    @Test("AC-4: [THK] -> delegate_execution -> [EXC] -> [THK] handles ARCHITECTURAL_BLOCKER, steps show .warning, and report returns to [THK]")
    @MainActor
    func delegationExecutionArchitecturalBlocker() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        // Шаг 1: [THK] вызывает delegate_execution
        mockClient.enqueueStep { _ in
            let args = #"{"task_specification":"\#(Tokens.excTaskSpec)","target_files":"\#(Tokens.excTargetFiles)"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.excCallID,
                    toolName: AgentCognitiveToolKind.delegateExecution.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Шаг 2: [EXC] обнаруживает архитектурный блокер
        mockClient.enqueueStep { _ in
            [
                .textDelta("\(AgentToolTokens.executionArchitecturalBlockerPrefix) \(Tokens.excBlockerSummary)")
            ]
        }
        // Шаг 3: [THK] получает отчёт о блокере и информирует пользователя
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.thkFinalAfterBlocker)
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient
        )

        let activeModules = Mutex<[AgentModelModuleKind]>([])
        let recordedBranches = Mutex<[(AgentModelModuleKind, String, String)]>([])

        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Thinking prompt",
            decisionSystemPrompt: "Decision prompt",
            executionSystemPrompt: "Execution prompt",
            thinkingChain: [Self.thkModel],
            decisionChain: [Self.decModel],
            executionChain: [Self.excModel]
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userGoal)],
            configuration: config,
            toolContext: toolContext,
            onActiveModuleChanged: { module in
                activeModules.withLock { $0.append(module) }
            },
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onBranchTurnRecorded: { module, req, resp in
                recordedBranches.withLock { $0.append((module, req, resp)) }
            }
        )

        guard case let .succeeded(accumulatedResponse, _, executedSteps, _) = outcome else {
            Issue.record("Expected cognitive graph turn to succeed")
            return
        }

        // 1. onActiveModuleChanged переключает [.thinking, .execution, .thinking]
        let observedModules = activeModules.withLock { $0 }
        #expect(observedModules == [.thinking, .execution, .thinking])

        // 2. onBranchTurnRecorded фиксирует обмен для .execution
        let branchExchanges = recordedBranches.withLock { $0 }
        #expect(branchExchanges.count == 1)
        #expect(branchExchanges[0].0 == .execution)
        #expect(branchExchanges[0].1.contains(Tokens.excTaskSpec))
        #expect(branchExchanges[0].2.contains(Tokens.excBlockerSummary))

        // 3. Шаг .cognitiveNode(.execution) получает статус .warning
        let excSteps = executedSteps.filter {
            if case .cognitiveNode(.execution) = $0.kind { return true }
            return false
        }
        #expect(excSteps.count == 1)
        #expect(excSteps[0].status == .warning)
        #expect(excSteps[0].title == AgentModelModuleKind.execution.bracketedBadge)

        // 4. Отчёт о блокере возвращён в [THK] и отражён в финальном ответе
        #expect(accumulatedResponse.contains(Tokens.thkFinalAfterBlocker))

        // 5. В запросе шага 3 к [THK] содержится tool-результат с отчётом о блокере
        #expect(mockClient.recordedRequests.count == 3)
        let thkStep2Request = mockClient.recordedRequests[2]
        let toolResultMsg = thkStep2Request.messages.first { $0.toolCallID != nil }
        #expect(toolResultMsg != nil)
        #expect(toolResultMsg?.content.contains(Tokens.excBlockerSummary) == true)
    }

    // MARK: - 4. Режим Models (0) (AC-7)

    @Test("AC-7: Models (0) mode omits consult_decision and delegate_execution from [THK] tool declarations")
    @MainActor
    func modelsZeroModeOmitsHandoffTools() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.noModelsText)
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient
        )

        // decisionChain и executionChain пусты
        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Thinking prompt",
            decisionSystemPrompt: nil,
            executionSystemPrompt: nil,
            thinkingChain: [Self.thkModel],
            decisionChain: [],
            executionChain: []
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userGoal)],
            configuration: config,
            toolContext: toolContext,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, _, _, _) = outcome else {
            Issue.record("Expected turn to succeed in Models (0) mode")
            return
        }

        #expect(accumulatedResponse.contains(Tokens.noModelsText))
        #expect(mockClient.recordedRequests.count == 1)

        // Проверяем, что когнитивные handoff-инструменты не переданы в LLM
        let offeredTools = mockClient.recordedRequests[0].tools
        #expect(!offeredTools.contains { $0.name == AgentCognitiveToolKind.consultDecision.rawValue })
        #expect(!offeredTools.contains { $0.name == AgentCognitiveToolKind.delegateExecution.rawValue })
    }

    // MARK: - 5. Сохранение 3 веток в JSONLSessionEventStore и синхронный откат Undo (AC-5, AC-6)

    @Test("AC-5, AC-6: Preserves 3 memory branches in JSONLSessionEventStore and atomically truncates on Undo")
    func threeBranchPersistenceAndUndoRollback() async throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: sessionsRootURL) }

        let store = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let catalogService = SessionCatalogService(sessionStore: store)
        let sessionID = UUID()
        let actorTag = AgentActorTag.mainAgent

        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: sessionsRootURL
        )
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: Tokens.undoSessionTitle,
            authority: authority
        )
        try await store.saveManifest(manifest)

        // Ход 1
        let turn1UserEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .userPromptSubmitted(promptPreview: Tokens.turn1UserPrompt, blobReference: nil)
        )
        try await store.appendEvent(turn1UserEvent)

        let turn1DecEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: .decision,
                requestPreview: Tokens.turn1DecQ,
                responsePreview: Tokens.turn1DecA
            )
        )
        try await store.appendEvent(turn1DecEvent)

        let turn1ExcEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: .execution,
                requestPreview: Tokens.turn1ExcQ,
                responsePreview: Tokens.turn1ExcA
            )
        )
        try await store.appendEvent(turn1ExcEvent)

        let turn1AgentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .agentResponseEmitted(responsePreview: Tokens.turn1Response, blobReference: nil)
        )
        try await store.appendEvent(turn1AgentEvent)

        // Ход 2
        let turn2UserEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .userPromptSubmitted(promptPreview: Tokens.turn2UserPrompt, blobReference: nil)
        )
        try await store.appendEvent(turn2UserEvent)

        let turn2DecEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: .decision,
                requestPreview: Tokens.turn2DecQ,
                responsePreview: Tokens.turn2DecA
            )
        )
        try await store.appendEvent(turn2DecEvent)

        let turn2ExcEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: .execution,
                requestPreview: Tokens.turn2ExcQ,
                responsePreview: Tokens.turn2ExcA
            )
        )
        try await store.appendEvent(turn2ExcEvent)

        let turn2AgentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .agentResponseEmitted(responsePreview: Tokens.turn2Response, blobReference: nil)
        )
        try await store.appendEvent(turn2AgentEvent)

        // 1. До Undo: в ветках .decision и .execution по 4 сообщения (по 2 обмена)
        let beforeUndo = try await catalogService.loadCognitiveBranchHistories(
            sessionID: sessionID,
            actorTag: actorTag
        )
        let decBefore = beforeUndo[.decision] ?? []
        let excBefore = beforeUndo[.execution] ?? []
        #expect(decBefore.count == 4)
        #expect(excBefore.count == 4)
        #expect(decBefore[0].content == Tokens.turn1DecQ)
        #expect(decBefore[1].content == Tokens.turn1DecA)
        #expect(decBefore[2].content == Tokens.turn2DecQ)
        #expect(decBefore[3].content == Tokens.turn2DecA)
        #expect(excBefore[0].content == Tokens.turn1ExcQ)
        #expect(excBefore[1].content == Tokens.turn1ExcA)
        #expect(excBefore[2].content == Tokens.turn2ExcQ)
        #expect(excBefore[3].content == Tokens.turn2ExcA)

        // 2. Откат Undo со второго хода пользователя
        let removedEvents = try await store.truncateEventsFrom(
            eventID: turn2UserEvent.id,
            sessionID: sessionID,
            actorTag: actorTag
        )
        #expect(removedEvents.count == 4)
        #expect(removedEvents.first?.id == turn2UserEvent.id)

        // 3. После Undo: обе ветки синхронно откатились к первому ходу (по 2 сообщения)
        let afterUndo = try await catalogService.loadCognitiveBranchHistories(
            sessionID: sessionID,
            actorTag: actorTag
        )
        let decAfter = afterUndo[.decision] ?? []
        let excAfter = afterUndo[.execution] ?? []
        #expect(decAfter.count == 2)
        #expect(excAfter.count == 2)
        #expect(decAfter[0].content == Tokens.turn1DecQ)
        #expect(decAfter[1].content == Tokens.turn1DecA)
        #expect(excAfter[0].content == Tokens.turn1ExcQ)
        #expect(excAfter[1].content == Tokens.turn1ExcA)
    }

    // MARK: - 6. Компиляция промптов SystemHarnessPromptCompiler (AC-10)

    @Test("AC-10: SystemHarnessPromptCompiler substitutes node prompts and tailors guidelines and skills per moduleKind")
    func systemHarnessPromptCompilationPerModuleKind() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let skillDir = tempRoot.appendingPathComponent("swift-guidelines", isDirectory: true)
        try FileManager.default.createDirectory(at: skillDir, withIntermediateDirectories: true)
        let skillFile = skillDir.appendingPathComponent(Tokens.skillFileName)
        try Data("# Skill Content".utf8).write(to: skillFile)

        let skillEntity = HarnessEntityDescriptor(
            id: Tokens.skillID,
            kind: .skill,
            scope: .global,
            title: Tokens.skillTitle,
            sourceDisplayPath: Tokens.skillFileName,
            canonicalFilePath: skillFile.resolvingSymlinksInPath().path,
            payload: .skill(
                description: Tokens.skillDescription,
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            )
        )
        let catalog = HarnessCatalogSnapshot(items: [skillEntity])

        let provider = DefaultSystemHarnessProvider.shared
        let blueprint = provider.blueprint(for: .mainAgent)
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let snapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()
        let compiler = SystemHarnessPromptCompiler()

        // 1. .decision: подставляет промпт [DEC], исключает <available_skills> и <tool_use_guidelines>
        let decOutput = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: catalog,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: .empty,
            moduleKind: .decision
        )
        #expect(decOutput.systemPrompt.contains(snapshot.decisionSystemPrompt))
        #expect(!decOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(!decOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
        #expect(decOutput.allowedReadOnlySkillDirectoryPaths.isEmpty)

        // 2. .execution: подставляет промпт [EXC], включает <tool_use_guidelines> и <available_skills>
        let excOutput = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: catalog,
            disabledHarnessIDs: [],
            includeToolGuidelines: false,
            contextGraph: .empty,
            moduleKind: .execution
        )
        #expect(excOutput.systemPrompt.contains(snapshot.executionSystemPrompt))
        #expect(excOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
        #expect(excOutput.systemPrompt.contains(provider.toolUseGuidelinesText))
        #expect(excOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(excOutput.allowedReadOnlySkillDirectoryPaths == [skillDir.resolvingSymlinksInPath().path])

        // 3. .thinking: базовый промпт, включает скиллы и инструкции инструментов
        let thkOutput = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: catalog,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: .empty,
            moduleKind: .thinking
        )
        #expect(thkOutput.systemPrompt.contains(manifest.systemPrompt))
        #expect(thkOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(thkOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
    }
}

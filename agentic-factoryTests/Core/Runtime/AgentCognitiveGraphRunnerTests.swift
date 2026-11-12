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

/// Детерминированный мок `LLMDecisionsClientProtocol` для тестирования негенеративного узла `[DEC]` в когнитивном графе (`con-runtime-decisions-api AC-1..AC-4`).
nonisolated private final class MockCognitiveDecisionsClient: LLMDecisionsClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMDecisionsRequest] = []
        var handlers: [@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse] = []
    }

    private let state = Mutex(State())

    func enqueue(_ handler: @escaping @Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse) {
        state.withLock { $0.handlers.append(handler) }
    }

    var recordedRequests: [LLMDecisionsRequest] {
        state.withLock { $0.recordedRequests }
    }

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        let handler = state.withLock { state -> (@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse)? in
            state.recordedRequests.append(request)
            guard !state.handlers.isEmpty else { return nil }
            return state.handlers.removeFirst()
        }
        return try await handler?(request) ?? LLMDecisionsResponse(answers: [:], usage: .zero)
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

        // Токены сквозного E2E-теста Кейса №3 (Context Graph Grounding)
        static let e2eGraphPrompt = "Using only query_context, list the tech stack, contracts, and AST #L symbols for module:billing.engine"
        static let e2eRootID = "graph:index"
        static let e2eRootStem = "index"
        static let e2eRootTitle = "index.md"
        static let e2eBillingModuleID = "module:billing.engine"
        static let e2eBillingModuleStem = "mod-billing-engine"
        static let e2eBillingModuleTitle = "Billing Engine"
        static let e2ePaymentContractID = "contract:payment.gateway"
        static let e2ePaymentContractStem = "con-payment-gateway"
        static let e2ePaymentContractTitle = "Payment Gateway Contract"
        static let e2eBillingSourcePath = "src/Billing/BillingEngine.swift"
        static let e2eSymbolBillingEngine = "BillingEngine"
        static let e2eSymbolRetryPolicy = "PaymentRetryPolicy"
        static let e2eSymbolConformance = "Sendable"
        static let e2eLine12 = 12
        static let e2eLine34 = 34
        static let e2eExpectedLine12Tag = "#L12"
        static let e2eExpectedLine34Tag = "#L34"
        static let e2eTechStackID = "backend-engine"
        static let e2eTechStackName = "Backend Service Engine"
        static let e2eQueryContextCallID = "call_qctx_e2e_1"
        static let e2eQueryContextArgsJSON = #"{"node_id":"module:billing.engine","depth":1,"include_ast":true}"#
        static let e2eGroundedFinalAnswer = "Tech stack: Backend Service Engine. Contract: contract:payment.gateway. AST: BillingEngine (#L12), PaymentRetryPolicy (#L34)."

        // Токены сквозного E2E-теста Кейса №2 (Full Graph Pipeline [THK] -> [DEC] -> [THK] -> [EXC] -> [THK] + edit_file README + блокировка write_file в [THK])
        static let e2ePipelineGoal = "Implement RateLimiter in Services/RateLimiter.swift, verify it, and update README.md"
        static let e2eReadmeFileName = "README.md"
        static let e2eReadmeInitialContent = "# Service\n- Architecture: Modular"
        static let e2eReadmeTargetLine = "- Architecture: Modular"
        static let e2eReadmeReplacementLine = "- Architecture: Modular\n- Rate Limiting: Token Bucket"
        static let e2eBlockedThkWriteCallID = "call_thk_blocked_write_0"
        static let e2eBlockedThkWriteErrorFragment = "is disabled in the [THK] Thinking node while [EXC] Execution node is active"
        static let e2eThkEditReadmeCallID = "call_thk_edit_readme_1"
        static let e2eRateLimitDecCallID = "call_dec_ratelimit_1"
        static let e2eRateLimitQuestion = "Which rate-limiting algorithm should we use?"
        static let e2eRateLimitOptions = "token-bucket, leaky-bucket"
        static let e2eRateLimitContext = "API Gateway burst traffic"
        static let e2eRateLimitResolved = "Use token-bucket algorithm for burst tolerance."
        static let e2eRateLimitExcCallID = "call_exc_ratelimit_1"
        static let e2eRateLimitSpec = "Create Services/RateLimiter.swift implementing token-bucket and run verification"
        static let e2eRateLimitTargetFile = "Services/RateLimiter.swift"
        static let e2eRateLimitVerifyCmd = "echo 'rate-limiter-verified'"
        static let e2eWriteCallID = "call_exc_write_1"
        static let e2eRunCmdCallID = "call_exc_run_1"
        static let e2eRateLimiterCode = "struct RateLimiter {\n    let capacity: Int\n}"
        static let e2eVerifyExpectedStdout = "rate-limiter-verified"
        static let e2eExcSummaryReport = "Created Services/RateLimiter.swift with token-bucket and verified exit_code: 0."
        static let e2ePipelineFinalAnswer = "RateLimiter is implemented in Services/RateLimiter.swift using token-bucket, verified, and documented in README.md."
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

    // MARK: - 1. Переход [THK] -> consult_decision -> [DEC] (Decisions API .resolved) -> [THK]

    @Test("AC-1..AC-4: [THK] -> consult_decision -> [DEC] (Decisions API .resolved) -> [THK] switches modules, keeps .decision stateless (0 branch history), and steps show .succeeded")
    @MainActor
    func transitionThinkingToDecisionResolvedAndBack() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        let mockDecisionsClient = MockCognitiveDecisionsClient()
        // Шаг 1: [THK] вызывает consult_decision со структурированным списком вопросов Decisions API
        mockClient.enqueueStep { _ in
            let args = #"{"context_summary":"\#(Tokens.decContext)","questions":[{"id":"cache_strategy","type":"choice","instructions":"\#(Tokens.decQuestion)","options":{"in_memory":"Use NSCache for zero I/O latency","on_disk":"Persist entries on disk"}}]}"#
            return [
                .textDelta(Tokens.thkStep1Text),
                .toolCall(AgentToolCall(
                    id: Tokens.decCallID,
                    toolName: AgentCognitiveToolKind.consultDecision.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Негенеративный вызов [DEC] возвращает калиброванные вероятности (0 выходных токенов)
        mockDecisionsClient.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.94, confidence: 0.96),
                    "cache_strategy": .choice(
                        selected: "in_memory",
                        probabilities: ["in_memory": 0.91, "on_disk": 0.09],
                        confidence: 0.91
                    )
                ],
                usage: LLMTokenUsage(inputTokens: 120, outputTokens: 0)
            )
        }
        // Шаг 2: [THK] получает структурированный вердикт и даёт финальный ответ
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.thkFinalAfterDecision)
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            decisionsClient: mockDecisionsClient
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

        // 1. onActiveModuleChanged переключается на .decision во время консультации и возвращается к .thinking
        let observedModules = activeModules.withLock { $0 }
        #expect(observedModules == [.thinking, .decision, .thinking, .thinking])

        // 2. AC-2: узел .decision полностью безконтекстный (0 записей в историю веток)
        let branchExchanges = recordedBranches.withLock { $0 }
        #expect(branchExchanges.isEmpty)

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

        // 5. Маршрутизация моделей проверена: 2 генеративных запроса к [THK] и 1 негенеративный запрос к [DEC]
        #expect(mockClient.recordedRequests.count == 2)
        #expect(mockClient.recordedRequests[0].model.id == Self.thkModel.id)
        #expect(mockClient.recordedRequests[1].model.id == Self.thkModel.id)
        #expect(mockDecisionsClient.recordedRequests.count == 1)
        #expect(mockDecisionsClient.recordedRequests[0].model.id == Self.decModel.id)
        #expect(mockDecisionsClient.recordedRequests[0].questions[DecisionsAPITokens.systemCanResolveQuestionKey] != nil)
        let resolvedToolMsg = mockClient.recordedRequests[1].messages.first { $0.toolCallID == Tokens.decCallID }
        #expect(resolvedToolMsg?.content.contains("selected=in_memory") == true)

        // 6. Strict Planner-Executor Tool Scoping: когда [EXC] активен, у [THK] есть только discovery + edit_file + handoff инструменты (без write_file и run_command)
        let thkToolNames = Set(mockClient.recordedRequests[0].tools.map(\.name))
        #expect(thkToolNames.contains(AgentToolKind.readFile.rawValue))
        #expect(thkToolNames.contains(AgentToolKind.searchCodebase.rawValue))
        #expect(thkToolNames.contains(AgentToolKind.queryContext.rawValue))
        #expect(thkToolNames.contains(AgentToolKind.editFile.rawValue))
        #expect(thkToolNames.contains(AgentCognitiveToolKind.consultDecision.rawValue))
        #expect(thkToolNames.contains(AgentCognitiveToolKind.delegateExecution.rawValue))
        #expect(!thkToolNames.contains(AgentToolKind.writeFile.rawValue))
        #expect(!thkToolNames.contains(AgentToolKind.runCommand.rawValue))
    }

    // MARK: - 2. Short-Circuit эскалация [THK] -> consult_decision -> [DEC] (can_resolve_without_user < 0.50)

    @Test("AC-4: [THK] -> consult_decision -> [DEC] Short-Circuit immediately terminates graph with 0 extra [THK] calls and returns escalation_question to user")
    @MainActor
    func transitionDecisionEscalateToUserHaltsGraph() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let mockClient = MockCognitiveEventStreamingClient()
        let mockDecisionsClient = MockCognitiveDecisionsClient()
        // Шаг 1: [THK] вызывает consult_decision с вопросом и подготовленным escalation_question
        mockClient.enqueueStep { _ in
            let args = #"{"context_summary":"Remote backup storage","questions":[{"id":"backup_backend","type":"choice","instructions":"\#(Tokens.decEscalateQuestion)","options":{"s3":"AWS S3","gcs":"Google Cloud Storage"}}],"escalation_question":"\#(Tokens.decEscalateUserQuestion)"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.decCallEscalateID,
                    toolName: AgentCognitiveToolKind.consultDecision.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Негенеративный [DEC] возвращает низкую вероятность самостоятельного разрешения (< 0.50) -> Short-Circuit
        mockDecisionsClient.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.22, confidence: 0.92),
                    "backup_backend": .choice(selected: "s3", probabilities: ["s3": 0.52, "gcs": 0.48], confidence: 0.52)
                ],
                usage: LLMTokenUsage(inputTokens: 95, outputTokens: 0)
            )
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            decisionsClient: mockDecisionsClient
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

        // 1. Ход завершается немедленно и escalation_question возвращается пользователю в accumulatedResponse
        #expect(accumulatedResponse.contains(Tokens.decEscalateUserQuestion))

        // 2. Ровно 1 генеративный запрос к [THK] и 1 негенеративный к [DEC] (граф остановлен без повторного цикла [THK])
        #expect(mockClient.recordedRequests.count == 1)
        #expect(mockDecisionsClient.recordedRequests.count == 1)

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

        // Проверяем, что когнитивные handoff-инструменты не переданы в LLM, но все 6 инструментов рабочей области доступны
        let offeredTools = mockClient.recordedRequests[0].tools
        #expect(!offeredTools.contains { $0.name == AgentCognitiveToolKind.consultDecision.rawValue })
        #expect(!offeredTools.contains { $0.name == AgentCognitiveToolKind.delegateExecution.rawValue })
        #expect(offeredTools.contains { $0.name == AgentToolKind.writeFile.rawValue })
        #expect(offeredTools.contains { $0.name == AgentToolKind.editFile.rawValue })
        #expect(offeredTools.contains { $0.name == AgentToolKind.runCommand.rawValue })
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

    // MARK: - 7. Сквозной E2E-тест Кейса №3: Context Graph Grounding через query_context без галлюцинаций

    @Test("E2E Case 3: [THK] receives <context_graph_index> with TOC guardrail and <tool_use_guidelines>, calls query_context, and receives exact CON relations and AST #L symbols in role: .tool")
    @MainActor
    func e2eContextGraphGroundingViaQueryContextWithoutHallucinations() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let keychain = try Self.makeKeychain()

        let astSymbols = [
            SwiftASTSymbolDescriptor(
                kind: .structDecl,
                name: Tokens.e2eSymbolBillingEngine,
                inheritanceTypes: [Tokens.e2eSymbolConformance],
                relativeFilePath: Tokens.e2eBillingSourcePath,
                lineNumber: Tokens.e2eLine12
            ),
            SwiftASTSymbolDescriptor(
                kind: .structDecl,
                name: Tokens.e2eSymbolRetryPolicy,
                inheritanceTypes: [Tokens.e2eSymbolConformance],
                relativeFilePath: Tokens.e2eBillingSourcePath,
                lineNumber: Tokens.e2eLine34
            )
        ]
        let rootNode = ContextGraphNodeDescriptor(
            id: Tokens.e2eRootID,
            fileStem: Tokens.e2eRootStem,
            kind: .index,
            layer: .crossCutting,
            title: Tokens.e2eRootTitle,
            summaryText: "Root index",
            markdownBody: "# Root",
            updatedAt: "2026-11-08",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: workspaceRoot.appendingPathComponent("index.md").path,
            relativeDisplayPath: ".context/index.md"
        )
        let contractNode = ContextGraphNodeDescriptor(
            id: Tokens.e2ePaymentContractID,
            fileStem: Tokens.e2ePaymentContractStem,
            kind: .contract,
            layer: .domain,
            title: Tokens.e2ePaymentContractTitle,
            summaryText: "Payment gateway contract",
            markdownBody: "# Contract",
            updatedAt: "2026-11-08",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: workspaceRoot.appendingPathComponent("con.md").path,
            relativeDisplayPath: ".context/entities/contracts/con.md"
        )
        let billingModuleNode = ContextGraphNodeDescriptor(
            id: Tokens.e2eBillingModuleID,
            fileStem: Tokens.e2eBillingModuleStem,
            kind: .module,
            layer: .core,
            title: Tokens.e2eBillingModuleTitle,
            summaryText: "Billing engine module",
            markdownBody: "# Billing Engine",
            updatedAt: "2026-11-08",
            tags: [],
            sourceFiles: [Tokens.e2eBillingSourcePath],
            missingSourceFiles: [],
            relations: [
                ContextRelationEdge(
                    kind: .implements,
                    rawTarget: Tokens.e2ePaymentContractID,
                    resolvedNodeID: Tokens.e2ePaymentContractID,
                    isBroken: false
                )
            ],
            astSymbols: astSymbols,
            validationIssues: [],
            canonicalFilePath: workspaceRoot.appendingPathComponent("mod.md").path,
            relativeDisplayPath: ".context/entities/modules/mod.md"
        )
        let contextSnapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [
                Tokens.e2eBillingModuleID: billingModuleNode,
                Tokens.e2ePaymentContractID: contractNode
            ],
            orderedNodes: [billingModuleNode, contractNode],
            untrackedSwiftRelativePaths: [],
            unindexedNodeIDs: [],
            techStack: [
                TechStackItemDescriptor(
                    id: Tokens.e2eTechStackID,
                    name: Tokens.e2eTechStackName,
                    category: .uiFramework,
                    evidenceSummary: "Service manifest"
                )
            ]
        )

        let promptBuilder = HarnessSystemPromptBuilder()
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let thinkingPromptOutput = promptBuilder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: contextSnapshot,
            moduleKind: .thinking
        )

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: workspaceRoot)
        let toolContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority,
            contextGraphSnapshot: contextSnapshot
        )

        let mockClient = MockCognitiveEventStreamingClient()
        // Шаг 1: Мок [THK] получает <context_graph_index> + TOC guardrail и вызывает query_context
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eQueryContextCallID,
                    toolName: AgentToolKind.queryContext.rawValue,
                    argumentsJSON: Tokens.e2eQueryContextArgsJSON
                ))
            ]
        }
        // Шаг 2: Мок [THK] получает XML-срез из role: .tool и формирует точный ответ
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.e2eGroundedFinalAnswer)
            ]
        }

        let runner = AgentCognitiveGraphRunner(keychainStore: keychain, llmClient: mockClient)
        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: thinkingPromptOutput.systemPrompt,
            decisionSystemPrompt: nil,
            executionSystemPrompt: nil,
            thinkingChain: [Self.thkModel],
            decisionChain: [],
            executionChain: []
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.e2eGraphPrompt)],
            configuration: config,
            toolContext: toolContext,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, _, executedSteps, _) = outcome else {
            Issue.record("Expected E2E Case 3 turn to succeed")
            return
        }

        let requests = mockClient.recordedRequests
        #expect(requests.count == 2)

        // 1. Проверяем, ЧТО агент отправил в модель на Шаге 1 (systemPrompt + tools)
        let step1Request = requests[0]
        #expect(step1Request.systemPrompt?.contains(AgentToolTokens.contextGraphIndexOpenTag) == true)
        #expect(step1Request.systemPrompt?.contains(SystemHarnessTokens.contextIndexTOCInstruction) == true)
        #expect(step1Request.systemPrompt?.contains(Tokens.e2eTechStackName) == true)
        #expect(step1Request.systemPrompt?.contains(Tokens.e2eBillingModuleID) == true)
        #expect(step1Request.systemPrompt?.contains(AgentToolTokens.toolGuidelinesOpenTag) == true)
        #expect(step1Request.tools.contains { $0.name == AgentToolKind.queryContext.rawValue })

        // 2. Проверяем, ЧТО агент отправил в модель на Шаге 2 после исполнения query_context (toolCallID)
        let step2Request = requests[1]
        let toolResultMsg = step2Request.messages.first {
            $0.toolCallID == Tokens.e2eQueryContextCallID
        }
        #expect(toolResultMsg != nil)
        #expect(toolResultMsg?.content.contains(Tokens.e2ePaymentContractID) == true)
        #expect(toolResultMsg?.content.contains(Tokens.e2eSymbolBillingEngine) == true)
        #expect(toolResultMsg?.content.contains(Tokens.e2eExpectedLine12Tag) == true)
        #expect(toolResultMsg?.content.contains(Tokens.e2eSymbolRetryPolicy) == true)
        #expect(toolResultMsg?.content.contains(Tokens.e2eExpectedLine34Tag) == true)

        // 3. Проверяем шаг в таймлайне и финальный ответ
        #expect(executedSteps.count == 1)
        #expect(executedSteps[0].title == AgentToolKind.queryContext.rawValue)
        #expect(executedSteps[0].status == .succeeded)
        #expect(accumulatedResponse == Tokens.e2eGroundedFinalAnswer)
    }

    // MARK: - 8. Сквозной E2E-тест Кейса №2: Полный конвейер [THK] -> блокировка write_file -> [DEC] -> [EXC] (write_file + run_command) -> [THK] (edit_file README.md)

    @Test("E2E Case 2: Full cognitive graph pipeline blocks direct write_file in [THK], routes through [DEC] and [EXC] for new file creation, allows inline edit_file on README.md in [THK], and isolates 3 memory branches")
    @MainActor
    func e2eFullCognitiveGraphPipelineWithScopedToolsAndIsolatedBranches() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let readmeURL = workspaceRoot.appendingPathComponent(Tokens.e2eReadmeFileName)
        try Data(Tokens.e2eReadmeInitialContent.utf8).write(to: readmeURL)

        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let promptBuilder = HarnessSystemPromptBuilder()
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let thkPrompt = promptBuilder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .thinking
        ).systemPrompt
        let decPrompt = promptBuilder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: false,
            moduleKind: .decision
        ).systemPrompt
        let excPrompt = promptBuilder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .execution
        ).systemPrompt

        let mockClient = MockCognitiveEventStreamingClient()
        let mockDecisionsClient = MockCognitiveDecisionsClient()
        // Запрос 0 ([THK]): модель пытается схитрить и вызвать write_file напрямую из [THK]
        mockClient.enqueueStep { _ in
            let writeArgs = #"{"path":"\#(Tokens.e2eRateLimitTargetFile)","content":"struct RateLimiter {}"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eBlockedThkWriteCallID,
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: writeArgs
                ))
            ]
        }
        // Запрос 1 ([THK]): получив жёсткий отказ от шлагбаума [THK], вызывает consult_decision -> [DEC]
        mockClient.enqueueStep { _ in
            let args = #"{"context_summary":"\#(Tokens.e2eRateLimitContext)","questions":[{"id":"rate_limit_algo","type":"choice","instructions":"\#(Tokens.e2eRateLimitQuestion)","options":{"token_bucket":"Burst tolerant","leaky_bucket":"Constant rate"}}]}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eRateLimitDecCallID,
                    toolName: AgentCognitiveToolKind.consultDecision.rawValue,
                    argumentsJSON: args
                ))
            ]
        }
        // Негенеративный вызов [DEC] (Decisions API): возвращает калиброванный ответ по token_bucket
        mockDecisionsClient.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.95, confidence: 0.97),
                    "rate_limit_algo": .choice(
                        selected: "token_bucket",
                        probabilities: ["token_bucket": 0.92, "leaky_bucket": 0.08],
                        confidence: 0.92
                    )
                ],
                usage: LLMTokenUsage(inputTokens: 130, outputTokens: 0)
            )
        }
        // Запрос 2 ([THK]): получив вердикт [DEC], вызывает delegate_execution -> [EXC] и одновременно точечно обновляет README.md через edit_file
        mockClient.enqueueStep { _ in
            let execArgs = #"{"task_specification":"\#(Tokens.e2eRateLimitSpec)","target_files":"\#(Tokens.e2eRateLimitTargetFile)","verification_command":"\#(Tokens.e2eRateLimitVerifyCmd)"}"#
            let editReadmeArgs = #"{"path":"\#(Tokens.e2eReadmeFileName)","target":"\#(Tokens.e2eReadmeTargetLine)","replacement":"- Architecture: Modular\n- Rate Limiting: Token Bucket"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eRateLimitExcCallID,
                    toolName: AgentCognitiveToolKind.delegateExecution.rawValue,
                    argumentsJSON: execArgs
                )),
                .toolCall(AgentToolCall(
                    id: Tokens.e2eThkEditReadmeCallID,
                    toolName: AgentToolKind.editFile.rawValue,
                    argumentsJSON: editReadmeArgs
                ))
            ]
        }
        // Запрос 3 ([EXC] шаг 1): создаёт файл через write_file и запускает проверку через run_command
        mockClient.enqueueStep { _ in
            let writeArgs = #"{"path":"\#(Tokens.e2eRateLimitTargetFile)","content":"struct RateLimiter {\n    let capacity: Int\n}"}"#
            let runArgs = #"{"command":"\#(Tokens.e2eRateLimitVerifyCmd)"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eWriteCallID,
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: writeArgs
                )),
                .toolCall(AgentToolCall(
                    id: Tokens.e2eRunCmdCallID,
                    toolName: AgentToolKind.runCommand.rawValue,
                    argumentsJSON: runArgs
                ))
            ]
        }
        // Запрос 4 ([EXC] шаг 2): видит успешную запись и вывод команды, возвращает финальный отчёт в [THK]
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.e2eExcSummaryReport)
            ]
        }
        // Запрос 5 ([THK]): получает отчёт от [EXC] и результат edit_file(README.md), формирует финальный ответ пользователю
        mockClient.enqueueStep { _ in
            [
                .textDelta(Tokens.e2ePipelineFinalAnswer)
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            decisionsClient: mockDecisionsClient
        )
        let activeModules = Mutex<[AgentModelModuleKind]>([])
        let recordedBranches = Mutex<[(AgentModelModuleKind, String, String)]>([])

        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: thkPrompt,
            decisionSystemPrompt: decPrompt,
            executionSystemPrompt: excPrompt,
            thinkingChain: [Self.thkModel],
            decisionChain: [Self.decModel],
            executionChain: [Self.excModel]
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.e2ePipelineGoal)],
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

        guard case let .succeeded(accumulatedResponse, modifiedRelativePaths, executedSteps, _) = outcome else {
            Issue.record("Expected E2E Case 2 full pipeline to succeed")
            return
        }

        let requests = mockClient.recordedRequests
        #expect(requests.count == 6)

        // 1. Запрос 0 ([THK]): только discovery + edit_file + handoff инструменты (без write_file и run_command)
        let req0Tools = Set(requests[0].tools.map(\.name))
        #expect(requests[0].model.id == Self.thkModel.id)
        #expect(req0Tools == [
            AgentToolKind.readFile.rawValue,
            AgentToolKind.searchCodebase.rawValue,
            AgentToolKind.queryContext.rawValue,
            AgentToolKind.editFile.rawValue,
            AgentCognitiveToolKind.consultDecision.rawValue,
            AgentCognitiveToolKind.delegateExecution.rawValue
        ])

        // 2. Запрос 1 ([THK]): шлагбаум заблокировал прямой вызов write_file и вернул требование использовать delegate_execution
        let blockedWriteToolMsg = requests[1].messages.first {
            $0.toolCallID == Tokens.e2eBlockedThkWriteCallID
        }
        #expect(blockedWriteToolMsg?.content.contains(Tokens.e2eBlockedThkWriteErrorFragment) == true)

        // 3. Негенеративный вызов [DEC]: модель [DEC], 0 истории чата, вопрос rate_limit_algo + системный гейт can_resolve_without_user
        #expect(mockDecisionsClient.recordedRequests.count == 1)
        #expect(mockDecisionsClient.recordedRequests[0].model.id == Self.decModel.id)
        #expect(mockDecisionsClient.recordedRequests[0].questions["rate_limit_algo"] != nil)
        #expect(mockDecisionsClient.recordedRequests[0].questions[DecisionsAPITokens.systemCanResolveQuestionKey] != nil)

        // 4. Запрос 2 ([THK]): калиброванный вердикт [DEC] доставлен в toolResult для вызова consult_decision
        #expect(requests[2].model.id == Self.thkModel.id)
        let decToolResult = requests[2].messages.first {
            $0.toolCallID == Tokens.e2eRateLimitDecCallID
        }
        #expect(decToolResult?.content.contains("selected=token_bucket") == true)

        // 5. Запрос 3 ([EXC] шаг 1): модель [EXC], все 6 автономных рабочих инструментов (включая write_file и run_command, без delegate_subagent при отключённом оркестраторе), без когнитивных тулов, изолированная ветка .execution
        let req3Tools = Set(requests[3].tools.map(\.name))
        let standaloneWorkspaceTools = Set(
            AgentToolKind.allCases
                .filter { $0 != .delegateSubagent && !$0.isBrowserTool }
                .map(\.rawValue)
        )
        #expect(requests[3].model.id == Self.excModel.id)
        #expect(req3Tools == standaloneWorkspaceTools)
        #expect(!requests[3].messages.contains { $0.content.contains(Tokens.e2eRateLimitQuestion) })
        #expect(requests[3].messages.last?.content.contains(Tokens.e2eRateLimitSpec) == true)

        // 6. Запрос 4 ([EXC] шаг 2): реальный файл создан на диске, Seatbelt выполнил команду, оба результата переданы в toolResult
        let createdFileURL = workspaceRoot.appendingPathComponent(Tokens.e2eRateLimitTargetFile)
        #expect(FileManager.default.fileExists(atPath: createdFileURL.path))
        let writeToolResult = requests[4].messages.first {
            $0.toolCallID == Tokens.e2eWriteCallID
        }
        let runToolResult = requests[4].messages.first {
            $0.toolCallID == Tokens.e2eRunCmdCallID
        }
        #expect(writeToolResult?.content.contains(Tokens.e2eRateLimitTargetFile) == true)
        #expect(runToolResult?.content.contains(Tokens.e2eVerifyExpectedStdout) == true)

        // 7. Запрос 5 ([THK]): отчёт [EXC] и успешное обновление README.md доставлены в [THK]
        let excToolResult = requests[5].messages.first {
            $0.toolCallID == Tokens.e2eRateLimitExcCallID
        }
        let editReadmeResult = requests[5].messages.first {
            $0.toolCallID == Tokens.e2eThkEditReadmeCallID
        }
        #expect(excToolResult?.content.contains(Tokens.e2eExcSummaryReport) == true)
        #expect(editReadmeResult?.content.contains(Tokens.e2eReadmeFileName) == true)
        let updatedReadmeText = try String(contentsOf: readmeURL, encoding: .utf8)
        #expect(updatedReadmeText.contains(Tokens.e2eReadmeReplacementLine))

        // 8. Проверяем модифицированные файлы (Services/RateLimiter.swift от [EXC] и README.md от [THK]), ветки памяти (0 для .decision, 1 для .execution) и шаги
        #expect(modifiedRelativePaths == [Tokens.e2eRateLimitTargetFile, Tokens.e2eReadmeFileName])
        let branches = recordedBranches.withLock { $0 }
        #expect(branches.count == 1)
        #expect(branches[0].0 == .execution)
        #expect(executedSteps.count == 6)
        #expect(executedSteps[0].status == .failed)
        #expect(executedSteps[1].title == AgentModelModuleKind.decision.bracketedBadge)
        #expect(executedSteps[2].title == AgentModelModuleKind.execution.bracketedBadge)
        #expect(executedSteps[3].title == AgentToolKind.writeFile.rawValue)
        #expect(executedSteps[4].title == AgentToolKind.runCommand.rawValue)
        #expect(executedSteps[5].title == AgentToolKind.editFile.rawValue)
        #expect(accumulatedResponse == Tokens.e2ePipelineFinalAnswer)
    }

    @Test("E2E Case 3: Graph runner emits fallback completion summary when tool iterations complete without final text")
    @MainActor
    func emitsFallbackCompletionSummaryWhenSilentToolCallsExhaustTransitions() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let readmeURL = workspaceRoot.appendingPathComponent(Tokens.e2eReadmeFileName)
        try Data(Tokens.e2eReadmeInitialContent.utf8).write(to: readmeURL)

        let keychain = try Self.makeKeychain()
        let mockClient = MockCognitiveEventStreamingClient()
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)

        // Единственная итерация (maxGraphTransitions = 1) выполняет silent tool call edit_file без текста
        mockClient.enqueueStep { _ in
            let editReadmeArgs = #"{"path":"\#(Tokens.e2eReadmeFileName)","target":"\#(Tokens.e2eReadmeTargetLine)","replacement":"- Architecture: Modular\n- Rate Limiting: Token Bucket"}"#
            return [
                .toolCall(AgentToolCall(
                    id: Tokens.e2eThkEditReadmeCallID,
                    toolName: AgentToolKind.editFile.rawValue,
                    argumentsJSON: editReadmeArgs
                ))
            ]
        }

        let runner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            maxGraphTransitions: 1
        )
        let emittedChunks = Mutex<[String]>([])
        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: nil,
            decisionSystemPrompt: nil,
            executionSystemPrompt: nil,
            thinkingChain: [Self.thkModel],
            decisionChain: [Self.decModel],
            executionChain: [Self.excModel]
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.e2ePipelineGoal)],
            configuration: config,
            toolContext: toolContext,
            onChunkEmitted: { chunk in
                emittedChunks.withLock { $0.append(chunk) }
            },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, _) = outcome else {
            Issue.record("Expected fallback summary turn to succeed")
            return
        }

        #expect(AgentToolTokens.maxGraphTransitionsPerTurn == 16)
        #expect(modifiedPaths == [Tokens.e2eReadmeFileName])
        #expect(executedSteps.count == 1)
        #expect(!accumulatedResponse.isEmpty)
        #expect(accumulatedResponse.contains(Tokens.e2eReadmeFileName))
        #expect(emittedChunks.withLock({ $0.joined() }) == accumulatedResponse)
    }
}

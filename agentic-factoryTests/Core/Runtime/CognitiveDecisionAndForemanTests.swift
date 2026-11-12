//
//  CognitiveDecisionAndForemanTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты вложенной схемы ConsultDecisionToolArguments, безконтекстного [DEC] (0 истории), Short-Circuit эскалации в Graph и Loop, инвариантности toolsSignatureHash и гейта регрессионных петель CognitiveLoopForemanEvaluator (con-runtime-decisions-api AC-2, AC-3, AC-4, AC-7 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Потокобезопасный мок потокового клиента для проверки итераций `[THK]` / `[EXC]` в `Graph` и `Loop`.
nonisolated private final class MockLoopAndGraphStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var stepHandlers: [@Sendable (LLMChatRequest) throws -> [LLMStreamEvent]] = []
    }

    private let state = Mutex(State())
    var recordedRequests: [LLMChatRequest] { state.withLock { $0.recordedRequests } }

    func enqueueStep(_ handler: @escaping @Sendable (LLMChatRequest) throws -> [LLMStreamEvent]) {
        state.withLock { $0.stepHandlers.append(handler) }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let handler = state.withLock { state -> (@Sendable (LLMChatRequest) throws -> [LLMStreamEvent])? in
            state.recordedRequests.append(request)
            return state.stepHandlers.isEmpty ? nil : state.stepHandlers.removeFirst()
        }
        return AsyncThrowingStream { continuation in
            do {
                for event in try handler?(request) ?? [] { continuation.yield(event) }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

/// Потокобезопасный мок `LLMDecisionsClientProtocol` для проверки запросов `[DEC]` и `Foreman`.
nonisolated private final class MockDecisionAndForemanClient: LLMDecisionsClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMDecisionsRequest] = []
        var handlers: [@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse] = []
    }

    private let state = Mutex(State())
    var recordedRequests: [LLMDecisionsRequest] { state.withLock { $0.recordedRequests } }

    func enqueue(_ handler: @escaping @Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse) {
        state.withLock { $0.handlers.append(handler) }
    }

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        let handler = state.withLock { state -> (@Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse)? in
            state.recordedRequests.append(request)
            return state.handlers.isEmpty ? nil : state.handlers.removeFirst()
        }
        return try await handler?(request) ?? LLMDecisionsResponse(answers: [:], usage: .zero)
    }
}

@Suite("ConsultDecision Schema, Loop/Graph Short-Circuit & Foreman SDD Tests (AC-2, AC-3, AC-4, AC-7)", .serialized)
struct CognitiveDecisionAndForemanTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-dec-foreman-"
        static let apiKey = "sk-test-decisions"
        static let provider = "OpenRouter"
        static let thkModelID = "anthropic/claude-sonnet-4"
        static let excModelID = "anthropic/claude-3.5-sonnet"
        static let decModelID = "typesafe/jev-large"

        static let userPrompt = "Refactor storage layer and verify tests"
        static let escalationPrompt = "Should we migrate legacy SQLite tables automatically or drop them?"
        static let resolvedSummary = "Proceeding with in-memory actor cache per [DEC] evaluation."
        static let loopFinalAfterForeman = "Switching strategy: reading target file first before editing."
        static let graphFinalAfterForeman = "Replanning architecture after [EXC] reported a Foreman regression loop."
        static let resetBannerMarker = "[DEC Foreman — Strategy Reset Required]"
        static let foremanAbortMarker = "Regression loop detected by [DEC] Foreman"

        static let missingEditPath = "NonExistentFile.swift"
        static let foremanErrCall1 = "call_err_1"
        static let foremanErrCall2 = "call_err_2"
        static let consultCallID = "call_consult_1"
        static let delegateCallID = "call_delegate_1"
    }

    private static let thkModel = LLMModelDescriptor(
        title: "Thinking Model", provider: Tokens.provider, modelIdentifier: Tokens.thkModelID, recommendedTag: .thinking, isDefault: true
    )
    private static let excModel = LLMModelDescriptor(
        title: "Execution Model", provider: Tokens.provider, modelIdentifier: Tokens.excModelID, recommendedTag: .execution
    )
    private static let decModel = LLMModelDescriptor(
        title: "Decision Model", provider: Tokens.provider, modelIdentifier: Tokens.decModelID, recommendedTag: .decision
    )

    private static func makeKeychain() throws -> InMemoryKeychainStore {
        let store = InMemoryKeychainStore()
        for model in [thkModel, excModel, decModel] {
            try store.saveAPIKey(Tokens.apiKey, forModelID: model.id)
        }
        return store
    }

    private static func makeNestedDecisionTool(
        enumValues: [String] = [DecisionsAPITokens.noul, DecisionsAPITokens.choice, DecisionsAPITokens.score],
        rubricItemType: String = AgentToolTokens.stringSchemaType
    ) -> AgentToolDefinition {
        AgentToolDefinition(
            name: AgentToolTokens.consultDecisionToolName,
            description: "Consult [DEC]",
            properties: [
                AgentToolParameterProperty(
                    name: AgentToolTokens.questionsParam,
                    type: AgentToolTokens.arraySchemaType,
                    description: "Questions list",
                    items: AgentToolSchemaItems(
                        type: AgentToolTokens.objectSchemaType,
                        properties: [
                            AgentToolParameterProperty(
                                name: AgentToolTokens.schemaTypeKey,
                                type: AgentToolTokens.stringSchemaType,
                                description: "Primitive kind",
                                enumValues: enumValues
                            ),
                            AgentToolParameterProperty(
                                name: AgentToolTokens.rubricLevelsParam,
                                type: AgentToolTokens.arraySchemaType,
                                description: "Ordered rubric",
                                items: AgentToolSchemaItems(type: rubricItemType)
                            )
                        ],
                        requiredParameters: [AgentToolTokens.schemaTypeKey]
                    )
                )
            ],
            requiredParameters: [AgentToolTokens.questionsParam]
        )
    }

    // MARK: - 1. ConsultDecisionToolArguments (Array & Map), Рекурсивная JSON Schema и makeToolsSignatureHash

    @Test("AC-3: ConsultDecisionToolArguments decodes array and map payloads, builds clean nested JSON Schema, and hashes nested enumValues/items/properties")
    func decodesConsultDecisionArgumentsAndHashesNestedSchemas() throws {
        let arrayJSON = """
        {
          "context_summary": "Storage trade-off",
          "questions": [
            { "id": "storage_engine", "type": "choice", "instructions": "Pick local persistence engine",
              "options": [{ "key": "sqlite", "description": "Relational SQL store" }, { "key": "jsonl", "description": "Append-only event log" }] },
            { "id": "migration_risk", "type": "score", "instructions": "Assess migration complexity",
              "rubric_levels": ["trivial", "moderate", "high"] },
            { "id": "backwards_compatible", "type": "noul", "instructions": "Existing manifests remain readable",
              "true_description": "Zero breaking schema changes", "false_description": "Requires migration script" }
          ],
          "escalation_question": "\(Tokens.escalationPrompt)"
        }
        """
        let fromArray = try JSONDecoder().decode(ConsultDecisionToolArguments.self, from: Data(arrayJSON.utf8))
        #expect(fromArray.contextSummary == "Storage trade-off")
        #expect(fromArray.questionOrder == ["storage_engine", "migration_risk", "backwards_compatible"])
        #expect(fromArray.escalationQuestion == Tokens.escalationPrompt)
        #expect(fromArray.questions["storage_engine"] == .choice(instructions: "Pick local persistence engine", criteria: ["sqlite": "Relational SQL store", "jsonl": "Append-only event log"]))
        #expect(fromArray.questions["migration_risk"] == .score(instructions: "Assess migration complexity", criteria: ["trivial", "moderate", "high"]))

        let mapJSON = #"{"contextSummary":"Map format","questions":{"is_idempotent":{"type":"noul","instructions":"Operation is idempotent"}}}"#
        let fromMap = try JSONDecoder().decode(ConsultDecisionToolArguments.self, from: Data(mapJSON.utf8))
        #expect(fromMap.contextSummary == "Map format")
        #expect(fromMap.questions["is_idempotent"] == .noul(instructions: "Operation is idempotent"))

        let baseTool = Self.makeNestedDecisionTool()
        let propsDict = try #require(baseTool.inputSchemaDictionary[AgentToolTokens.schemaPropertiesKey] as? [String: Any])
        let questionsDict = try #require(propsDict[AgentToolTokens.questionsParam] as? [String: Any])
        #expect(questionsDict[AgentToolTokens.schemaPropertiesKey] == nil)
        let itemsDict = try #require(questionsDict[AgentToolTokens.schemaItemsKey] as? [String: Any])
        let itemProps = try #require(itemsDict[AgentToolTokens.schemaPropertiesKey] as? [String: Any])
        let typeProp = try #require(itemProps[AgentToolTokens.schemaTypeKey] as? [String: Any])
        #expect(typeProp[AgentToolTokens.schemaPropertiesKey] == nil)
        #expect(typeProp[AgentToolTokens.schemaEnumKey] as? [String] == [DecisionsAPITokens.noul, DecisionsAPITokens.choice, DecisionsAPITokens.score])

        let baseHash = LLMPromptCacheWirePolicy.makeToolsSignatureHash([baseTool])
        let mutatedEnumTool = Self.makeNestedDecisionTool(enumValues: [DecisionsAPITokens.noul, DecisionsAPITokens.choice])
        let mutatedItemsTool = Self.makeNestedDecisionTool(rubricItemType: AgentToolTokens.integerSchemaType)
        #expect(LLMPromptCacheWirePolicy.makeToolsSignatureHash([mutatedEnumTool]) != baseHash)
        #expect(LLMPromptCacheWirePolicy.makeToolsSignatureHash([mutatedItemsTool]) != baseHash)
    }

    // MARK: - 2. Short-Circuit эскалация в Graph и Loop с 0 лишних вызовов [THK]/[MA]

    @Test("AC-4: Graph and Loop immediately short-circuit to user with 0 extra LLM calls when can_resolve_without_user < 0.50 or choice.confidence < 0.65")
    @MainActor
    func shortCircuitsEscalationInGraphAndLoopWithZeroExtraLLMCalls() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()
        let consultArgsJSON = #"{"context_summary":"DB schema","questions":[{"id":"migration_mode","type":"choice","instructions":"Choose policy","options":{"auto":"Auto","drop":"Drop"}}],"escalation_question":"\#(Tokens.escalationPrompt)"}"#

        // 2.1. Graph Short-Circuit при can_resolve_without_user < 0.50
        let graphLLM = MockLoopAndGraphStreamingClient()
        graphLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.consultCallID, toolName: AgentToolTokens.consultDecisionToolName, argumentsJSON: consultArgsJSON))]
        }
        let graphDec = MockDecisionAndForemanClient()
        graphDec.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.25, confidence: 0.90),
                    "migration_mode": .choice(selected: "auto", probabilities: ["auto": 0.80, "drop": 0.20], confidence: 0.80)
                ],
                usage: LLMTokenUsage(inputTokens: 90, outputTokens: 0)
            )
        }

        let graphRunner = AgentCognitiveGraphRunner(keychainStore: keychain, llmClient: graphLLM, decisionsClient: graphDec)
        let graphChunks = Mutex<[String]>([])
        let graphOutcome = await graphRunner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            configuration: CognitiveGraphTurnConfiguration(
                thinkingSystemPrompt: "THK", decisionSystemPrompt: "DEC", executionSystemPrompt: "EXC",
                thinkingChain: [Self.thkModel], decisionChain: [Self.decModel], executionChain: [Self.excModel]
            ),
            toolContext: toolContext,
            onChunkEmitted: { chunk in graphChunks.withLock { $0.append(chunk) } },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )
        #expect(graphOutcome.accumulatedResponse == Tokens.escalationPrompt)
        #expect(graphChunks.withLock({ $0.joined() }) == Tokens.escalationPrompt)
        #expect(graphLLM.recordedRequests.count == 1)

        // 2.2. Loop Short-Circuit при choice.confidence < 0.65 (даже при высоком can_resolve_without_user)
        let loopLLM = MockLoopAndGraphStreamingClient()
        loopLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.consultCallID, toolName: AgentToolTokens.consultDecisionToolName, argumentsJSON: consultArgsJSON))]
        }
        let loopDec = MockDecisionAndForemanClient()
        loopDec.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.85, confidence: 0.90),
                    "migration_mode": .choice(selected: "auto", probabilities: ["auto": 0.55, "drop": 0.45], confidence: 0.52)
                ],
                usage: LLMTokenUsage(inputTokens: 85, outputTokens: 0)
            )
        }

        let loopRunner = AgentReActLoopRunner(keychainStore: keychain, llmClient: loopLLM, decisionsClient: loopDec)
        let loopChunks = Mutex<[String]>([])
        let loopOutcome = await loopRunner.run(
            actorTag: .mainAgent, initialMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            systemPrompt: "Loop prompt", thinkingChain: [Self.thkModel], executionChain: [Self.excModel],
            decisionChain: [Self.decModel], decisionSystemPrompt: "DEC prompt", toolContext: toolContext,
            onChunkEmitted: { chunk in loopChunks.withLock { $0.append(chunk) } }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        #expect(loopOutcome.accumulatedResponse == Tokens.escalationPrompt)
        #expect(loopChunks.withLock({ $0.joined() }) == Tokens.escalationPrompt)
        #expect(loopLLM.recordedRequests.count == 1)
    }

    // MARK: - 3. Loop .resolved + инвариантность toolsSignatureHash + запрет у саб-агентов + 0 истории .decision

    @Test("AC-2 & AC-4: Loop resolves consult_decision with auto-injected gate, preserves identical toolsSignatureHash across steps 1..2, omits consult_decision for subagents/empty chain, and keeps .decision branch at 0 messages")
    @MainActor
    func verifiesLoopResolvedConsultationHashInvarianceAndStatelessDecisionStore() async throws {
        var branchStore = CognitiveBranchContextStore(
            thinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            priorBranchHistories: [.decision: [LLMChatMessage(role: .user, content: "stale")]]
        )
        branchStore.append(LLMChatMessage(role: .user, content: "ignored"), to: .decision)
        branchStore.appendBranchExchange(module: .decision, requestText: "q", responseText: "a")
        #expect(branchStore.messages(for: .decision).isEmpty)

        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()

        let loopLLM = MockLoopAndGraphStreamingClient()
        loopLLM.enqueueStep { _ in
            let args = #"{"context_summary":"Cache policy","questions":[{"id":"use_actor_cache","type":"noul","instructions":"Actor cache satisfies concurrency rules"}]}"#
            return [.toolCall(AgentToolCall(id: Tokens.consultCallID, toolName: AgentToolTokens.consultDecisionToolName, argumentsJSON: args))]
        }
        loopLLM.enqueueStep { _ in [.textDelta(Tokens.resolvedSummary)] }

        let loopDec = MockDecisionAndForemanClient()
        loopDec.enqueue { _ in
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.93, confidence: 0.96),
                    "use_actor_cache": .noul(probability: 0.91, confidence: 0.94)
                ],
                usage: LLMTokenUsage(inputTokens: 110, outputTokens: 0)
            )
        }

        let loopRunner = AgentReActLoopRunner(keychainStore: keychain, llmClient: loopLLM, decisionsClient: loopDec)
        let outcome = await loopRunner.run(
            actorTag: .mainAgent, initialMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            systemPrompt: "Loop prompt", thinkingChain: [Self.thkModel], executionChain: [Self.excModel],
            decisionChain: [Self.decModel], decisionSystemPrompt: "DEC rules", toolContext: toolContext,
            onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        #expect(outcome.accumulatedResponse == Tokens.resolvedSummary)
        #expect(loopDec.recordedRequests.count == 1)
        #expect(loopDec.recordedRequests[0].questions[DecisionsAPITokens.systemCanResolveQuestionKey] != nil)
        #expect(loopLLM.recordedRequests.count == 2)

        let hashStep1 = LLMPromptCacheWirePolicy.makeToolsSignatureHash(loopLLM.recordedRequests[0].tools)
        let hashStep2 = LLMPromptCacheWirePolicy.makeToolsSignatureHash(loopLLM.recordedRequests[1].tools)
        #expect(hashStep1 == hashStep2)
        #expect(loopLLM.recordedRequests[0].tools.contains { $0.name == AgentToolTokens.consultDecisionToolName })

        // Саб-агент и пустая decisionChain НЕ получают consult_decision
        let subLLM = MockLoopAndGraphStreamingClient()
        subLLM.enqueueStep { _ in [.textDelta("Subagent done")] }
        subLLM.enqueueStep { _ in [.textDelta("Empty chain done")] }
        let subRunner = AgentReActLoopRunner(keychainStore: keychain, llmClient: subLLM, decisionsClient: loopDec)
        _ = await subRunner.run(
            actorTag: .subAgent(index: 1), initialMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            systemPrompt: "Subagent", thinkingChain: [Self.thkModel], executionChain: [Self.excModel],
            decisionChain: [Self.decModel], toolContext: toolContext,
            onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        _ = await subRunner.run(
            actorTag: .mainAgent, initialMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            systemPrompt: "Main without DEC", thinkingChain: [Self.thkModel], executionChain: [Self.excModel],
            decisionChain: [], toolContext: toolContext,
            onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        #expect(subLLM.recordedRequests.count == 2)
        #expect(!subLLM.recordedRequests[0].tools.contains { $0.name == AgentToolTokens.consultDecisionToolName })
        #expect(!subLLM.recordedRequests[1].tools.contains { $0.name == AgentToolTokens.consultDecisionToolName })
    }

    // MARK: - 4. CognitiveLoopForemanEvaluator в ForemanTrackerState, Graph [EXC] и Loop (AC-7)

    @Test("AC-7: Foreman resets streak on clean step, aborts Graph [EXC] as .architecturalBlocker after 2 error steps, and appends KV-cache-safe reset notice in Loop")
    @MainActor
    func triggersForemanOnConsecutiveErrorsInGraphAndLoop() async throws {
        var tracker = ForemanTrackerState()
        tracker.recordIterationToolResults([AgentToolResult(toolCallID: "1", toolName: "edit_file", content: "err 1", isError: true)])
        #expect(tracker.consecutiveErrorIterations == 1)
        tracker.recordIterationToolResults([AgentToolResult(toolCallID: "2", toolName: "read_file", content: "ok", isError: false)])
        #expect(tracker.consecutiveErrorIterations == 0)
        tracker.recordIterationToolResults([AgentToolResult(toolCallID: "3", toolName: "edit_file", content: "err A", isError: true)])
        tracker.recordIterationToolResults([AgentToolResult(toolCallID: "4", toolName: "edit_file", content: "err B", isError: true)])
        #expect(tracker.consecutiveErrorIterations == DecisionsAPITokens.foremanConsecutiveErrorTriggerCount)

        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = try Self.makeKeychain()
        let failingEditArgs = #"{"path":"\#(Tokens.missingEditPath)","target":"old","replacement":"new"}"#
        let abortForemanResponse = LLMDecisionsResponse(
            answers: [
                DecisionsAPITokens.foremanProgressQuestionKey: .noul(probability: 0.12, confidence: 0.91),
                DecisionsAPITokens.foremanActionQuestionKey: .choice(
                    selected: DecisionsAPITokens.foremanOptionAbortAndReplan,
                    probabilities: [DecisionsAPITokens.foremanOptionAbortAndReplan: 0.88, DecisionsAPITokens.foremanOptionContinueFixing: 0.12],
                    confidence: 0.88
                )
            ],
            usage: LLMTokenUsage(inputTokens: 140, outputTokens: 0)
        )

        // 4.1. Graph [EXC]: 2 ошибки подряд -> Foreman abort_and_replan -> досрочный возврат .architecturalBlocker в [THK]
        let graphLLM = MockLoopAndGraphStreamingClient()
        graphLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.delegateCallID, toolName: AgentToolTokens.delegateExecutionToolName, argumentsJSON: #"{"task_specification":"Fix file"}"#))]
        }
        graphLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.foremanErrCall1, toolName: AgentToolTokens.editFileToolName, argumentsJSON: failingEditArgs))]
        }
        graphLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.foremanErrCall2, toolName: AgentToolTokens.editFileToolName, argumentsJSON: failingEditArgs))]
        }
        graphLLM.enqueueStep { _ in [.textDelta(Tokens.graphFinalAfterForeman)] }

        let foremanDec = MockDecisionAndForemanClient()
        foremanDec.enqueue { _ in abortForemanResponse }

        let graphRunner = AgentCognitiveGraphRunner(keychainStore: keychain, llmClient: graphLLM, decisionsClient: foremanDec)
        let graphOutcome = await graphRunner.run(
            actorTag: .mainAgent,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            configuration: CognitiveGraphTurnConfiguration(
                thinkingSystemPrompt: "THK", decisionSystemPrompt: "DEC", executionSystemPrompt: "EXC",
                thinkingChain: [Self.thkModel], decisionChain: [Self.decModel], executionChain: [Self.excModel]
            ),
            toolContext: toolContext,
            onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        #expect(graphOutcome.accumulatedResponse == Tokens.graphFinalAfterForeman)
        #expect(foremanDec.recordedRequests.count == 1)
        let thkAfterAbortReq = try #require(graphLLM.recordedRequests.last)
        let delegateToolMsg = thkAfterAbortReq.messages.first { $0.toolCallID == Tokens.delegateCallID }
        #expect(delegateToolMsg?.content.contains(ExecutionCompletionStatus.architecturalBlocker.rawValue.uppercased()) == true)
        #expect(delegateToolMsg?.content.contains(Tokens.foremanAbortMarker) == true)

        // 4.2. Loop: 2 ошибки подряд -> Foreman дописывает директиву смены стратегии в хвост последнего tool_result
        let loopLLM = MockLoopAndGraphStreamingClient()
        loopLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.foremanErrCall1, toolName: AgentToolTokens.editFileToolName, argumentsJSON: failingEditArgs))]
        }
        loopLLM.enqueueStep { _ in
            [.toolCall(AgentToolCall(id: Tokens.foremanErrCall2, toolName: AgentToolTokens.editFileToolName, argumentsJSON: failingEditArgs))]
        }
        loopLLM.enqueueStep { _ in [.textDelta(Tokens.loopFinalAfterForeman)] }
        foremanDec.enqueue { _ in abortForemanResponse }

        let loopRunner = AgentReActLoopRunner(keychainStore: keychain, llmClient: loopLLM, decisionsClient: foremanDec)
        let loopOutcome = await loopRunner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: Tokens.userPrompt)],
            systemPrompt: "Loop",
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            decisionChain: [Self.decModel],
            toolContext: toolContext,
            onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
        )
        #expect(loopOutcome.accumulatedResponse == Tokens.loopFinalAfterForeman)
        #expect(loopLLM.recordedRequests.count == 3)
        let step2Prefix = Array(loopLLM.recordedRequests[1].messages)
        let step3Messages = loopLLM.recordedRequests[2].messages
        #expect(Array(step3Messages.prefix(step2Prefix.count)) == step2Prefix)
        #expect(step3Messages.last?.toolCallID == Tokens.foremanErrCall2)
        #expect(step3Messages.last?.content.contains(Tokens.resetBannerMarker) == true)
    }
}

// ABOUTME: EngineRuntimeTests/AgentCognitiveGraphAndForemanTests.swift
// ROLE: Модульные тесты когнитивного графа Think ⇄ Decide → Execute, изоляции веток памяти, Short-Circuit эскалации, Foreman и SubagentFanOut.
// BOUNDARIES: Детерминированные in-memory клиенты без внешних HTTP-запросов, GUI-окон и модификации хост-окружения.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("AgentCognitiveGraphRunner, BranchContextStore, Short-Circuit Decide & SubagentFanOut")
struct AgentCognitiveGraphAndForemanTests {
    private typealias InMemoryKeychainStore = InMemoryTestKeychainStore

    private final class ModuleRoutingStreamingClient: LLMStreamingClientProtocol, Sendable {
        private let thinkingSteps: MutexBox<[[LLMStreamEvent]]>
        private let executionSteps: MutexBox<[[LLMStreamEvent]]>
        let thinkingRequests = MutexBox<[LLMChatRequest]>([])
        let executionRequests = MutexBox<[LLMChatRequest]>([])

        init(
            thinkingSteps: [[LLMStreamEvent]],
            executionSteps: [[LLMStreamEvent]] = []
        ) {
            self.thinkingSteps = MutexBox(thinkingSteps)
            self.executionSteps = MutexBox(executionSteps)
        }

        func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { continuation in continuation.finish() }
        }

        func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
            let isExecution = request.model.modelIdentifier.contains("exc")
            let events: [LLMStreamEvent]
            if isExecution {
                executionRequests.withLock { $0.append(request) }
                events = executionSteps.withLock { $0.isEmpty ? [] : $0.removeFirst() }
            } else {
                thinkingRequests.withLock { $0.append(request) }
                events = thinkingSteps.withLock { $0.isEmpty ? [] : $0.removeFirst() }
            }
            return AsyncThrowingStream { continuation in
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            }
        }
    }

    private final class ScriptedDecisionsClient: LLMDecisionsClientProtocol, Sendable {
        private let responses: MutexBox<[LLMDecisionsResponse]>
        let capturedRequests = MutexBox<[LLMDecisionsRequest]>([])

        init(_ responses: [LLMDecisionsResponse]) {
            self.responses = MutexBox(responses)
        }

        // swiftlint:disable:next async_without_await
        func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
            capturedRequests.withLock { $0.append(request) }
            return responses
                .withLock { $0.isEmpty ? LLMDecisionsResponse(answers: [:], usage: .zero) : $0.removeFirst() }
        }
    }

    private final class LaneTrackingToolDispatcher: AgentToolDispatching, Sendable {
        let registeredDefinitions: [AgentToolDefinition] = []
        let activeByAgent = MutexBox<[String: Int]>([:])
        let maxConcurrentAcrossLanes = MutexBox<Int>(0)
        let currentTotalActive = AtomicCounter(0)
        let sameLaneOverlapDetected = MutexBox<Bool>(false)
        let executionOrderByAgent = MutexBox<[String: [String]]>([:])

        func summarizeArguments(for call: AgentToolCall) -> String {
            call.id
        }

        func dispatch(call: AgentToolCall, context: AgentToolExecutionContext) async -> AgentToolDispatchOutcome {
            let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
            let agent = (args[AgentToolTokens.agentParam] as? String) ?? "unknown"

            let nowActive = currentTotalActive.increment()
            maxConcurrentAcrossLanes.withLock { $0 = max($0, nowActive) }

            activeByAgent.withLock { map in
                let prev = map[agent, default: 0]
                if prev > 0 {
                    sameLaneOverlapDetected.withLock { $0 = true }
                }
                map[agent] = prev + 1
            }
            executionOrderByAgent.withLock { $0[agent, default: []].append(call.id) }

            try? await Task.sleep(for: .milliseconds(25))

            activeByAgent.withLock { map in
                map[agent] = max(0, (map[agent] ?? 1) - 1)
            }
            _ = currentTotalActive.decrement()

            return AgentToolDispatchOutcome(
                result: AgentToolResult(
                    toolCallID: call.id,
                    toolName: call.toolName,
                    content: "done:\(call.id):\(agent)",
                    isError: false
                ),
                argumentSummary: call.id
            )
        }
    }

    private static func makeModel(title: String, modelID: String) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: UUID(),
            title: title,
            provider: "google",
            modelIdentifier: modelID
        )
    }

    private static func makeTempWorkspace() throws -> (url: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("cog-graph-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL,
            isWorkspaceTrusted: true
        )
        let context = AgentToolExecutionContext(
            sessionID: UUID(),
            actorTag: .defaultRoot,
            workspaceAuthority: authority,
            contextGraphMode: .disabled
        )
        return (rootURL, context)
    }

    @Test
    func `CognitiveBranchContextStore guarantees 0 history in Decide and tracks isolated branch token savings`() {
        var store = CognitiveBranchContextStore(
            thinkingMessages: [LLMChatMessage(role: .user, content: "Design modular architecture")],
            priorBranchHistories: [
                .execution: [LLMChatMessage(role: .agent, content: String(repeating: "code ", count: 80))],
                .decision: [LLMChatMessage(role: .user, content: "must be ignored")]
            ]
        )

        #expect(store.messages(for: .decision).isEmpty)
        store.append(LLMChatMessage(role: .user, content: "still ignored"), to: .decision)
        store.appendBranchExchange(module: .decision, requestText: "q", responseText: "a")
        #expect(store.messages(for: .decision).isEmpty)

        #expect(store.messages(for: .thinking).count == 1)
        #expect(store.messages(for: .execution).count == 1)
        #expect(store.isolatedSavedTokens(excluding: .thinking) > 0)
        #expect(store.isolatedSavedTokens(excluding: .execution) > 0)
    }

    private static func encodeDecisionCallJSON(_ args: ConsultDecisionToolArguments) throws -> String {
        let data = try JSONEncoder().encode(args)
        return String(decoding: data, as: UTF8.self)
    }

    @Test
    func `Short-Circuits consult_decision directly to user when calibrated confidence falls below threshold`(
    ) async throws {
        let thkModel = Self.makeModel(title: "Thinking", modelID: "gemini-thk")
        let decModel = Self.makeModel(title: "Decision", modelID: "gemini-decision-1")
        let keychain = InMemoryKeychainStore([thkModel.id: "sk-thk", decModel.id: "sk-dec"])
        let consultCall = try makeAmbiguousStorageConsultCall()

        // Второй шаг Think не должен быть вызван благодаря Short-Circuit!
        let streamingClient = ModuleRoutingStreamingClient(
            thinkingSteps: [
                [.textDelta("Checking architecture rules."), .toolCall(consultCall)],
                [.textDelta("UNEXPECTED SECOND THINKING STEP")]
            ]
        )
        let decisionsClient = ScriptedDecisionsClient([
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.25, confidence: 0.92),
                    "storage_engine": .choice(
                        selected: "jsonl",
                        probabilities: ["jsonl": 0.52, "sqlite": 0.48],
                        confidence: 0.40
                    )
                ],
                usage: LLMTokenUsage(inputTokens: 80, outputTokens: 0)
            )
        ])

        let graphRunner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: streamingClient,
            decisionsClient: decisionsClient,
            sleepProvider: { _ in }
        )
        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Think",
            decisionSystemPrompt: "Decide invariants",
            executionSystemPrompt: nil,
            thinkingChain: [thkModel],
            decisionChain: [decModel],
            executionChain: []
        )

        let outcome = await graphRunner.run(
            actorTag: .defaultRoot,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: "Implement session persistence")],
            configuration: config,
            toolContext: nil,
            callbacks: AgentCognitiveGraphRunner.TurnCallbacks(
                onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
            )
        )

        #expect(streamingClient.thinkingRequests.value.count == 1)
        let decRequest = try #require(decisionsClient.capturedRequests.value.first)
        #expect(decRequest.questions[DecisionsAPITokens.systemCanResolveQuestionKey] != nil)
        #expect(
            outcome.accumulatedResponse ==
                "Checking architecture rules.\n\nShould we use SQLite or append-only JSONL for session storage?"
        )
        #expect(outcome.executedSteps.first?.status == .warning)
    }

    private func makeAmbiguousStorageConsultCall() throws -> AgentToolCall {
        let consultArgs = ConsultDecisionToolArguments(
            contextSummary: "Storage backend is ambiguous between SQLite and JSONL.",
            questions: [
                "storage_engine": .choice(
                    instructions: "Pick storage backend",
                    criteria: ["sqlite": "Relational DB", "jsonl": "Append-only log"]
                )
            ],
            questionOrder: ["storage_engine"],
            escalationQuestion: "Should we use SQLite or append-only JSONL for session storage?"
        )
        return try AgentToolCall(
            id: "consult-1",
            toolName: AgentToolTokens.consultDecisionToolName,
            argumentsJSON: Self.encodeDecisionCallJSON(consultArgs)
        )
    }

    @Test
    func `Executes full Think -> Decide -> Execute -> Think graph, blocks direct write_file in Think, and records branch turns`(
    ) async throws {
        let (workspaceURL, toolContext) = try Self.makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let (keychain, config) = makeFullGraphKeychainAndConfig()
        let (streamingClient, decisionsClient) = try makeFullGraphClients()

        let recordedBranches = MutexBox<[(AgentModelModuleKind, String, String)]>([])
        let graphRunner = AgentCognitiveGraphRunner(
            keychainStore: keychain,
            llmClient: streamingClient,
            decisionsClient: decisionsClient,
            sleepProvider: { _ in }
        )

        let outcome = await graphRunner.run(
            actorTag: .defaultRoot,
            initialThinkingMessages: [LLMChatMessage(role: .user, content: "Create EngineService")],
            configuration: config,
            toolContext: toolContext,
            callbacks: AgentCognitiveGraphRunner.TurnCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in },
                onBranchTurnRecorded: { module, req, resp in
                    recordedBranches.withLock { $0.append((module, req, resp)) }
                }
            )
        )

        #expect(outcome.accumulatedResponse == "Graph turn completed cleanly.")
        #expect(decisionsClient.capturedRequests.value.count == 1)
        #expect(outcome.modifiedRelativePaths == ["Sources/EngineService.swift"])
        #expect(!FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent("Direct.swift").path))
        #expect(FileManager.default
            .fileExists(atPath: workspaceURL.appendingPathComponent("Sources/EngineService.swift").path))
        #expect(recordedBranches.value.count == 1)
        #expect(recordedBranches.value[0].0 == .execution)
        #expect(recordedBranches.value[0].2.contains("Implemented EngineService"))

        let firstExecRequest = try #require(streamingClient.executionRequests.value.first)
        #expect(firstExecRequest.messages.count == 1)
        #expect(firstExecRequest.messages[0].content.contains("Create EngineService.swift"))
    }

    private func makeFullGraphKeychainAndConfig() -> (InMemoryKeychainStore, CognitiveGraphTurnConfiguration) {
        let thkModel = Self.makeModel(title: "Thinking", modelID: "model-thk")
        let decModel = Self.makeModel(title: "Decision", modelID: "gemini-decision-1")
        let excModel = Self.makeModel(title: "Execution", modelID: "model-exc")
        let keychain = InMemoryKeychainStore([
            thkModel.id: "sk-thk",
            decModel.id: "sk-dec",
            excModel.id: "sk-exc"
        ])
        let config = CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: "Think prompt",
            decisionSystemPrompt: "Decision prompt",
            executionSystemPrompt: "Execution prompt",
            thinkingChain: [thkModel],
            decisionChain: [decModel],
            executionChain: [excModel]
        )
        return (keychain, config)
    }

    private func makeFullGraphClients() throws -> (ModuleRoutingStreamingClient, ScriptedDecisionsClient) {
        let disallowedWriteInThk = AgentToolCall(
            id: "bad-write",
            toolName: AgentToolTokens.writeFileToolName,
            argumentsJSON: #"{"path":"Direct.swift","content":"nope"}"#
        )
        let consultArgs = ConsultDecisionToolArguments(
            contextSummary: "Choose visibility modifier for EngineRuntime types.",
            questions: [
                "visibility": .choice(
                    instructions: "Select modifier",
                    criteria: ["package": "Package scope", "public": "Public API"]
                )
            ],
            questionOrder: ["visibility"]
        )
        let consultCall = try AgentToolCall(
            id: "dec-ok",
            toolName: AgentToolTokens.consultDecisionToolName,
            argumentsJSON: Self.encodeDecisionCallJSON(consultArgs)
        )
        let delegateExecCall = AgentToolCall(
            id: "del-exc-1",
            toolName: AgentCognitiveToolKind.delegateExecution.rawValue,
            argumentsJSON: #"{"task_specification":"Create EngineService.swift","target_files":"Sources/EngineService.swift"}"#
        )
        let excWriteCall = AgentToolCall(
            id: "exc-write-1",
            toolName: AgentToolTokens.writeFileToolName,
            argumentsJSON: #"{"path":"Sources/EngineService.swift","content":"package struct EngineService {}\n"}"#
        )

        let streamingClient = ModuleRoutingStreamingClient(
            thinkingSteps: [
                [.toolCall(disallowedWriteInThk), .toolCall(consultCall)],
                [.toolCall(delegateExecCall)],
                [.textDelta("Graph turn completed cleanly.")]
            ],
            executionSteps: [
                [.toolCall(excWriteCall)],
                [.textDelta("Implemented EngineService with package visibility.")]
            ]
        )
        let decisionsClient = ScriptedDecisionsClient([
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.systemCanResolveQuestionKey: .noul(probability: 0.95, confidence: 0.96),
                    "visibility": .choice(
                        selected: "package",
                        probabilities: ["package": 0.94, "public": 0.06],
                        confidence: 0.94
                    )
                ],
                usage: LLMTokenUsage(inputTokens: 64, outputTokens: 0)
            )
        ])
        return (streamingClient, decisionsClient)
    }

    @Test
    func `SubagentFanOut runs distinct subagents concurrently, serializes same-agent lane, and preserves call order`(
    ) async throws {
        let (workspaceURL, toolContext) = try Self.makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let laneDispatcher = LaneTrackingToolDispatcher()
        let executor = CognitiveNodeChainExecutor(
            keychainStore: InMemoryKeychainStore(),
            llmClient: ModuleRoutingStreamingClient(thinkingSteps: []),
            toolDispatcher: laneDispatcher,
            sleepProvider: { _ in }
        )

        let calls: [AgentToolCall] = [
            AgentToolCall(
                id: "call-0",
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsJSON: #"{"agent":"explorer-1","objective":"Scan A"}"#
            ),
            AgentToolCall(
                id: "call-1",
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsJSON: #"{"agent":"reviewer-1","objective":"Audit B"}"#
            ),
            AgentToolCall(
                id: "call-2",
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsJSON: #"{"agent":"explorer-1","objective":"Scan C"}"#
            )
        ]

        let batchOutcome = await executor.executeSubagentFanOutBatch(
            calls: calls,
            toolContext: toolContext,
            onStepStarted: nil,
            onStepCompleted: nil,
            onCaptureFileCheckpoint: nil,
            onLogEmitted: { _ in }
        )

        #expect(batchOutcome.map(\.result.toolCallID) == ["call-0", "call-1", "call-2"])
        #expect(laneDispatcher.sameLaneOverlapDetected.value == false)
        #expect(laneDispatcher.executionOrderByAgent.value["explorer-1"] == ["call-0", "call-2"])
        #expect(laneDispatcher.maxConcurrentAcrossLanes.value >= 2)
    }
}

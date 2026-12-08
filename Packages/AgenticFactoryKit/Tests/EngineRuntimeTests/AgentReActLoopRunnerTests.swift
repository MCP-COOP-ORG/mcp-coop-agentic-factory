// ABOUTME: EngineRuntimeTests/AgentReActLoopRunnerTests.swift
// ROLE: Модульные тесты линейного цикла AgentReActLoopRunner (Think -> Execute, масштабирование /goal, Sticky Read-Only гейт, failover и Foreman).
// BOUNDARIES: Изолированные in-memory моки и временные директории без внешних сетевых запросов, диалогов UI и системного Keychain.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("AgentReActLoopRunner Multi-Step Routing, Gates, Failover & Foreman")
struct AgentReActLoopRunnerTests {
    private typealias InMemoryKeychainStore = InMemoryTestKeychainStore

    private final class ScriptedStreamingClient: LLMStreamingClientProtocol, Sendable {
        enum StepBehavior: Sendable {
            case events([LLMStreamEvent])
            case failure(any Error)
        }

        private let scriptedSteps: MutexBox<[StepBehavior]>
        let capturedRequests = MutexBox<[LLMChatRequest]>([])

        init(_ steps: [StepBehavior]) {
            self.scriptedSteps = MutexBox(steps)
        }

        func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { continuation in continuation.finish() }
        }

        func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
            capturedRequests.withLock { $0.append(request) }
            let nextBehavior: StepBehavior? = scriptedSteps.withLock { queue in
                guard !queue.isEmpty else { return nil }
                return queue.removeFirst()
            }
            return AsyncThrowingStream { continuation in
                guard let nextBehavior else {
                    continuation.finish()
                    return
                }
                switch nextBehavior {
                case let .events(events):
                    for event in events {
                        continuation.yield(event)
                    }
                    continuation.finish()
                case let .failure(error):
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private final class ScriptedDecisionsClient: LLMDecisionsClientProtocol, Sendable {
        private let responses: MutexBox<[LLMDecisionsResponse]>
        let capturedRequests = MutexBox<[LLMDecisionsRequest]>([])

        init(_ responses: [LLMDecisionsResponse] = []) {
            self.responses = MutexBox(responses)
        }

        // swiftlint:disable:next async_without_await
        func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
            capturedRequests.withLock { $0.append(request) }
            return responses.withLock { queue in
                if !queue.isEmpty {
                    return queue.removeFirst()
                }
                return LLMDecisionsResponse(answers: [:], usage: .zero)
            }
        }
    }

    private static func makeModel(title: String, modelID: String) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: UUID(),
            title: title,
            provider: "openai",
            modelIdentifier: modelID
        )
    }

    private static func makeTempWorkspace() throws -> (url: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("react-loop-\(UUID().uuidString)", isDirectory: true)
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
    func `Routes Step 1 via Think and Step 2+ via Execute, captures file checkpoints, and computes diff stats`(
    ) async throws {
        let (workspaceURL, toolContext) = try Self.makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let thkModel = Self.makeModel(title: "Thinking Primary", modelID: "gpt-thk")
        let excModel = Self.makeModel(title: "Execution Primary", modelID: "gpt-exc")
        let keychain = InMemoryKeychainStore([thkModel.id: "sk-thk-secret", excModel.id: "sk-exc-secret"])
        let streamingClient = makeStepRoutingStreamingClient()

        let activeModules = MutexBox<[AgentModelModuleKind]>([])
        let checkpointedPaths = MutexBox<[String]>([])
        let telemetryReports = MutexBox<[CognitiveStepTelemetryReport]>([])
        let streamedChunks = MutexBox<[String]>([])

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: streamingClient,
            sleepProvider: { _ in }
        )

        let outcome = await runner.run(
            actorTag: .defaultRoot,
            initialMessages: [LLMChatMessage(role: .user, content: "Create Sources/Greeting.swift")],
            chains: AgentReActLoopRunner.LoopModelChains(
                thinkingChain: [thkModel],
                executionChain: [excModel],
                systemPrompt: "System rules"
            ),
            toolContext: toolContext,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onActiveModuleChanged: { mod in activeModules.withLock { $0.append(mod) } },
                onChunkEmitted: { chunk in streamedChunks.withLock { $0.append(chunk) } },
                onPartialStepReset: {},
                onLogEmitted: { _ in },
                onCaptureFileCheckpoint: { path in checkpointedPaths.withLock { $0.append(path) } },
                onStepTelemetryEmitted: { report in telemetryReports.withLock { $0.append(report) } }
            )
        )

        let finalResponse = try #require(outcome.accumulatedResponse)
        #expect(finalResponse == "Planning file creation.\n\nCreated Greeting.swift successfully.")
        #expect(outcome.modifiedRelativePaths == ["Sources/Greeting.swift"])
        #expect(activeModules.value == [.thinking, .execution])
        #expect(checkpointedPaths.value == ["Sources/Greeting.swift"])
        assertStepRoutingTelemetryAndFiles(
            outcome: outcome,
            reports: telemetryReports.value,
            workspaceURL: workspaceURL
        )
    }

    private func makeStepRoutingStreamingClient() -> ScriptedStreamingClient {
        let writeCall = AgentToolCall(
            id: "call-write-1",
            toolName: AgentToolTokens.writeFileToolName,
            argumentsJSON: #"{"path":"Sources/Greeting.swift","content":"let greeting = \"hello\"\n"}"#
        )
        return ScriptedStreamingClient([
            .events([
                .textDelta("Planning file creation."),
                .toolCall(writeCall),
                .usage(LLMTokenUsage(inputTokens: 120, outputTokens: 25))
            ]),
            .events([
                .textDelta("Created Greeting.swift successfully."),
                .usage(LLMTokenUsage(inputTokens: 160, outputTokens: 18))
            ])
        ])
    }

    private func assertStepRoutingTelemetryAndFiles(
        outcome: AgentReActLoopOutcome,
        reports: [CognitiveStepTelemetryReport],
        workspaceURL: URL
    ) {
        #expect(reports.count == 2)
        #expect(reports[0].moduleKind == .thinking)
        #expect(reports[0].finishStatus == .toolCalls)
        #expect(reports[1].moduleKind == .execution)
        #expect(reports[1].finishStatus == .completed)
        #expect(outcome.executedSteps.count == 1)
        #expect(outcome.executedSteps[0].status == .succeeded)
        #expect(outcome.executedSteps[0].diffStat?.addedLines == 1)
        let written = try? String(
            contentsOf: workspaceURL.appendingPathComponent("Sources/Greeting.swift"),
            encoding: .utf8
        )
        #expect(written?.contains("hello") == true)
    }

    @Test
    func `Scales iteration budget via /goal multiplier and enforces Sticky Read-Only gate`() async throws {
        let (workspaceURL, toolContext) = try Self.makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let readmeURL = workspaceURL.appendingPathComponent("README.md")
        try "Initial docs\n".write(to: readmeURL, atomically: true, encoding: .utf8)

        let model = Self.makeModel(title: "Unified Model", modelID: "gpt-unified")
        let keychain = InMemoryKeychainStore([model.id: "sk-key"])

        let readCall = AgentToolCall(
            id: "c-1",
            toolName: AgentToolTokens.readFileToolName,
            argumentsJSON: #"{"path":"README.md"}"#
        )
        let blockedWriteCall = AgentToolCall(
            id: "c-2",
            toolName: AgentToolTokens.writeFileToolName,
            argumentsJSON: #"{"path":"Blocked.txt","content":"forbidden"}"#
        )
        let secondReadCall = AgentToolCall(
            id: "c-3",
            toolName: AgentToolTokens.readFileToolName,
            argumentsJSON: #"{"path":"README.md"}"#
        )

        // Базовый лимит = 2, но с множителем /goal (x2) доступно 4 итерации, поэтому 3-шаговая траектория завершается
        // штатно.
        let streamingClient = ScriptedStreamingClient([
            .events([.toolCall(readCall)]),
            .events([.toolCall(blockedWriteCall)]),
            .events([.toolCall(secondReadCall)]),
            .events([.textDelta("Read-only inspection finished.")])
        ])

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: streamingClient,
            maxIterations: 2,
            sleepProvider: { _ in }
        )

        let outcome = await runner.run(
            actorTag: .defaultRoot,
            initialMessages: [LLMChatMessage(role: .user, content: "Inspect repository safely")],
            chains: AgentReActLoopRunner.LoopModelChains(thinkingChain: [model], executionChain: []),
            toolContext: toolContext,
            slashCommandDirectiveXML: "<slash_command name=\"plan\" read_only=\"true\"/>",
            blocksMutatingTools: true,
            iterationMultiplier: SlashCommandTokens.defaultGoalIterationMultiplier,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in }, onPartialStepReset: {}, onLogEmitted: { _ in }
            )
        )

        #expect(outcome.accumulatedResponse == "Read-only inspection finished.")
        #expect(outcome.modifiedRelativePaths == [])
        #expect(!FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent("Blocked.txt").path))

        let warningGateSteps = outcome.executedSteps.filter {
            $0.kind == .custom(SlashCommandTokens.processStepReadOnlyGate) && $0.status == .warning
        }
        #expect(warningGateSteps.count == 1)
        #expect(warningGateSteps[0].targetLabel == AgentToolTokens.writeFileToolName)
    }

    @Test
    func `Fails over to secondary model on primary error and injects KV-cache-safe Foreman reset directive`(
    ) async throws {
        let (workspaceURL, toolContext) = try Self.makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let primaryModel = Self.makeModel(title: "Broken Primary", modelID: "m-broken")
        let fallbackModel = Self.makeModel(title: "Healthy Fallback", modelID: "m-healthy")
        let decisionModel = Self.makeModel(title: "Foreman Decision", modelID: "gemini-decision-1")
        let keychain = InMemoryKeychainStore([fallbackModel.id: "sk-fallback", decisionModel.id: "sk-decision"])
        let (streamingClient, decisionsClient) = makeFailoverForemanClients()

        let partialResets = AtomicCounter(0)
        let telemetryReports = MutexBox<[CognitiveStepTelemetryReport]>([])
        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: streamingClient,
            decisionsClient: decisionsClient,
            sleepProvider: { _ in }
        )

        let outcome = await runner.run(
            actorTag: .defaultRoot,
            initialMessages: [LLMChatMessage(role: .user, content: "Fix missing module import")],
            chains: AgentReActLoopRunner.LoopModelChains(
                thinkingChain: [primaryModel, fallbackModel],
                executionChain: [fallbackModel],
                decisionChain: [decisionModel],
                systemPrompt: "System"
            ),
            toolContext: toolContext,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: { _ = partialResets.increment() },
                onLogEmitted: { _ in },
                onStepTelemetryEmitted: { report in telemetryReports.withLock { $0.append(report) } }
            )
        )

        #expect(outcome.accumulatedResponse == "Switched approach after Foreman warning.")
        #expect(partialResets.value == 1)
        #expect(telemetryReports.value.first?.cacheAnalytics.cacheBustReason == .modelFallback)

        let foremanSteps = outcome.executedSteps.filter {
            $0.kind == .cognitiveNode(.decision) && $0.targetLabel == ForemanEvaluatorTokens.foremanStepTargetLabel
        }
        #expect(foremanSteps.count == 1)

        let thirdStepRequest = try #require(streamingClient.capturedRequests.value.last)
        let toolMessages = thirdStepRequest.messages.filter { $0.toolCallID != nil }
        #expect(toolMessages.count == 2)
        #expect(!toolMessages[0].content.contains(ForemanEvaluatorTokens.loopResetPrefix))
        #expect(toolMessages[1].content.contains(ForemanEvaluatorTokens.loopResetPrefix))
    }

    private func makeFailoverForemanClients() -> (ScriptedStreamingClient, ScriptedDecisionsClient) {
        let failingRead1 = AgentToolCall(
            id: "err-1",
            toolName: AgentToolTokens.readFileToolName,
            argumentsJSON: #"{"path":"MissingOne.swift"}"#
        )
        let failingRead2 = AgentToolCall(
            id: "err-2",
            toolName: AgentToolTokens.readFileToolName,
            argumentsJSON: #"{"path":"MissingTwo.swift"}"#
        )
        let streamingClient = ScriptedStreamingClient([
            .events([.toolCall(failingRead1)]),
            .events([.toolCall(failingRead2)]),
            .events([.textDelta("Switched approach after Foreman warning.")])
        ])
        let decisionsClient = ScriptedDecisionsClient([
            LLMDecisionsResponse(
                answers: [
                    DecisionsAPITokens.foremanProgressQuestionKey: .noul(probability: 0.12, confidence: 0.90),
                    DecisionsAPITokens.foremanActionQuestionKey: .choice(
                        selected: DecisionsAPITokens.foremanOptionAbortAndReplan,
                        probabilities: [
                            DecisionsAPITokens.foremanOptionAbortAndReplan: 0.88,
                            DecisionsAPITokens.foremanOptionContinueFixing: 0.12
                        ],
                        confidence: 0.88
                    )
                ],
                usage: LLMTokenUsage(inputTokens: 90, outputTokens: 0)
            )
        ])
        return (streamingClient, decisionsClient)
    }
}

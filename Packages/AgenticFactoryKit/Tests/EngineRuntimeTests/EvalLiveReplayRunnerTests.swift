// ABOUTME: EngineRuntimeTests/EvalLiveReplayRunnerTests.swift
// ROLE: Детерминированные офлайн-тесты EvalLiveReplayRunner и хелперов EvalTrajectoryGrader.
// BOUNDARIES: Без реальных сетевых вызовов и системного Keychain; только in-memory стабы LLMStreamingClientProtocol и Keychain.
// CONTEXT: Тестовый таргет EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import Foundation
import Testing

// MARK: - Тесты EvalLiveReplayRunner

@Suite("EvalLiveReplayRunner")
struct EvalLiveReplayRunnerTests {
    private static func makeModel(provider: String = LLMProviderPreset.openAI.rawValue) -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "Live Replay Test Model",
            provider: provider,
            modelIdentifier: "gpt-test-replay",
            recommendedTag: .execution
        )
    }

    @Test
    func `Valid live replay uses SystemHarness tool schemas and produces passed trace`() async {
        let model = Self.makeModel()
        let capturedRequest = MutexBox<LLMChatRequest?>(nil)
        let streaming = StubStreamingClient { request in
            capturedRequest.withLock { $0 = request }
            return StubStreamingClient.eventsStream([
                .toolCall(AgentToolCall(id: "call-1", toolName: "read_file", argumentsJSON: #"{"path":"README.md"}"#)),
                .toolCall(
                    AgentToolCall(
                        id: "call-2",
                        toolName: "edit_file",
                        argumentsJSON: #"{"path":"README.md","target":"old","replacement":"new"}"#
                    )
                ),
                .textDelta("Updated README."),
                .usage(LLMTokenUsage(inputTokens: 120, outputTokens: 45))
            ])
        }
        let runner = EvalLiveReplayRunner(
            streamingClient: streaming,
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-live-valid-key-1234"])
        )
        let spec = EvalLiveReplaySpec(
            id: "replay-valid-1",
            title: "Valid read before edit",
            prompt: "Read README.md and update it.",
            diagnosticContext: "Previous run skipped read_file.",
            expectation: EvalTrajectoryExpectation(
                requiredToolsBeforeEdit: ["read_file"],
                forbiddenTools: ["rm_rf"],
                maxSteps: 6,
                allowForemanLoop: false,
                allowToolSchemaErrors: false
            )
        )

        let result = await runner.replay(spec: spec, model: model)
        let outcome = EvalTrajectoryGrader().grade(
            caseInput: spec.caseInput,
            trace: result.trace,
            hadForemanLoop: false,
            totalTokens: result.totalTokens,
            latencyMs: result.latencyMs
        )

        #expect(result.errorMessage == nil)
        #expect(result.responseText == "Updated README.")
        #expect(result.totalTokens == 165)
        #expect(result.latencyMs >= 0)
        #expect(result.trace.map(\.toolName) == ["read_file", "edit_file"])
        #expect(result.trace.allSatisfy { $0.succeeded })
        #expect(outcome.passed == true)
        #expect(outcome.totalTokens == 165)
        #expect(outcome.latencyMs >= 0)
        #expect(capturedRequest.withLock { $0?.tools.count } == 5)
    }

    @Test
    func `Malformed JSON or missing required tool parameters fail schema validation`() async {
        let model = Self.makeModel()
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.eventsStream([
                .toolCall(AgentToolCall(id: "call-1", toolName: "read_file", argumentsJSON: "{}")),
                .toolCall(AgentToolCall(
                    id: "call-2",
                    toolName: "edit_file",
                    argumentsJSON: #"{"path":"Package.swift"}"#
                )),
                .toolCall(AgentToolCall(id: "call-3", toolName: "run_command", argumentsJSON: "{invalid-json"))
            ])
        }
        let runner = EvalLiveReplayRunner(
            streamingClient: streaming,
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-live-schema-key-1234"])
        )
        let spec = EvalLiveReplaySpec(
            id: "replay-schema-1",
            title: "Malformed or incomplete tool arguments",
            prompt: "Edit Package.swift cleanly.",
            expectation: EvalTrajectoryExpectation(
                requiredToolsBeforeEdit: ["read_file"],
                allowToolSchemaErrors: false
            )
        )

        let result = await runner.replay(spec: spec, model: model)
        let outcome = EvalTrajectoryGrader().grade(
            caseInput: spec.caseInput,
            trace: result.trace,
            hadForemanLoop: false,
            totalTokens: result.totalTokens,
            latencyMs: result.latencyMs
        )

        #expect(result.errorMessage == nil)
        #expect(result.trace.count == 3)
        #expect(result.trace.allSatisfy { !$0.succeeded && $0.errorCode == "tool_schema_error" })
        #expect(outcome.passed == false)
        #expect(!outcome.failureReasons.isEmpty)
    }

    @Test
    func `Missing API key fails without calling streaming client and redacts secrets on error`() async {
        let model = Self.makeModel()
        let missingKeyClient = StubStreamingClient { _ in
            StubStreamingClient.eventsStream([.textDelta("unreachable")])
        }
        let missingKeyRunner = EvalLiveReplayRunner(
            streamingClient: missingKeyClient,
            keychainStore: InMemoryTestKeychainStore()
        )
        let spec = EvalLiveReplaySpec(id: "replay-key-1", title: "Missing key", prompt: "Inspect file.")

        let missingResult = await missingKeyRunner.replay(spec: spec, model: model)
        #expect(missingResult.errorMessage != nil)
        #expect(missingResult.trace.isEmpty)
        #expect(missingKeyClient.callCount == 0)

        let secretKey = "sk-super-secret-value-987654"
        let failingClient = StubStreamingClient { _ in
            StubStreamingClient.failingStream(
                LLMRuntimeError.networkFailure(
                    message: "Unauthorized for \(secretKey) and Bearer tok_secret_abcdef12345"
                )
            )
        }
        let redactingRunner = EvalLiveReplayRunner(
            streamingClient: failingClient,
            keychainStore: InMemoryTestKeychainStore([model.id: secretKey])
        )

        let errorResult = await redactingRunner.replay(spec: spec, model: model)
        #expect(errorResult.errorMessage != nil)
        #expect(errorResult.errorMessage?.contains(secretKey) == false)
        #expect(errorResult.errorMessage?.contains("tok_secret_abcdef12345") == false)
        #expect(errorResult.errorMessage?.contains("[REDACTED]") == true)
    }

    @Test
    func `Timeout cancels hanging stream cleanly and returns timed-out error result`() async {
        let model = Self.makeModel()
        let cancelledBox = MutexBox(false)
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.hangingStream {
                cancelledBox.withLock { $0 = true }
            }
        }
        let runner = EvalLiveReplayRunner(
            streamingClient: streaming,
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-live-timeout-key"]),
            timeoutSleep: { _ in
                try await Task.sleep(for: .milliseconds(20))
            }
        )
        let spec = EvalLiveReplaySpec(id: "replay-timeout-1", title: "Timeout", prompt: "Hang forever.")

        let result = await runner.replay(spec: spec, model: model, timeoutSeconds: 5.0)
        try? await Task.sleep(for: .milliseconds(20))

        #expect(streaming.callCount == 1)
        #expect(cancelledBox.withLock { $0 } == true)
        #expect(result.errorMessage?.lowercased().contains("timed out") == true)
    }

    @Test
    func `ExpectedPass inversion and replay error merging work deterministically`() {
        let failedOutcome = EvalCaseOutcome(
            id: "neg-1",
            title: "Negative fixture",
            passed: false,
            stepCount: 2,
            totalTokens: 100,
            latencyMs: 50,
            failureReasons: ["Used forbidden tool: rm_rf."]
        )
        let invertedPass = EvalTrajectoryGrader.applyExpectedPass(false, to: failedOutcome)
        #expect(invertedPass.passed == true)
        #expect(invertedPass.failureReasons.isEmpty)

        let passedOutcome = EvalCaseOutcome(
            id: "neg-2",
            title: "Missed violation",
            passed: true,
            stepCount: 1,
            totalTokens: 50,
            latencyMs: 30,
            failureReasons: []
        )
        let invertedFail = EvalTrajectoryGrader.applyExpectedPass(false, to: passedOutcome)
        #expect(invertedFail.passed == false)
        #expect(!invertedFail.failureReasons.isEmpty)

        let merged = EvalTrajectoryGrader.mergeReplayError("Live replay timed out after 30s.", into: passedOutcome)
        #expect(merged.passed == false)
        #expect(merged.failureReasons == ["Live replay timed out after 30s."])
    }
}

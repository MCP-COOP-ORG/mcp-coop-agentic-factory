// ABOUTME: EngineRuntimeTests/ModelReadinessProbeTests.swift
// ROLE: Детерминированные юнит-тесты сервиса ModelReadinessProbeService для ролей Think, Decide, Execute, таймаутов и отмены.
// BOUNDARIES: Без реальных сетевых вызовов и системного Keychain; только in-memory стабы протоколов LLM.
// CONTEXT: Тестовый таргет EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import Foundation
import Testing

// MARK: - Детерминированные тестовые двойники клиентов LLM

final class StubStreamingClient: LLMStreamingClientProtocol, Sendable {
    typealias Handler = @Sendable (LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error>

    private let handler: Handler
    private let callCountBox = MutexBox(0)

    var callCount: Int {
        callCountBox.withLock { $0 }
    }

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let events = streamChatEvents(request: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        if case let .textDelta(text) = event {
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in task.cancel() }
        }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        callCountBox.withLock { $0 += 1 }
        return handler(request)
    }

    static func eventsStream(_ events: [LLMStreamEvent]) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }

    static func failingStream(_ error: any Error) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: error)
        }
    }

    private static let hangingSleepSeconds = 60

    static func hangingStream(
        onCancel: (@Sendable () -> Void)? = nil
    ) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .seconds(hangingSleepSeconds))
                continuation.finish()
            }
            continuation.onTermination = { @Sendable _ in
                onCancel?()
                task.cancel()
            }
        }
    }
}

private final class StubDecisionsClient: LLMDecisionsClientProtocol, Sendable {
    typealias Handler = @Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse

    private let handler: Handler
    private let callCountBox = MutexBox(0)

    var callCount: Int {
        callCountBox.withLock { $0 }
    }

    private static let allowProbability = 0.98
    private static let denyProbability = 0.02
    private static let stubInputTokens = 12

    init(handler: @escaping Handler = { _ in
        LLMDecisionsResponse(
            answers: [
                "probe_routing": .choice(
                    selected: "ALLOW",
                    probabilities: ["ALLOW": allowProbability, "DENY": denyProbability],
                    confidence: allowProbability
                )
            ],
            usage: LLMTokenUsage(inputTokens: stubInputTokens, outputTokens: 0)
        )
    }) {
        self.handler = handler
    }

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        callCountBox.withLock { $0 += 1 }
        return try await handler(request)
    }
}

// MARK: - Набор тестов ModelReadinessProbeService

@Suite("ModelReadinessProbeService")
struct ModelReadinessProbeTests {
    private static func makeModel(
        role: AgentModelModuleKind,
        provider: String = LLMProviderPreset.openAI.rawValue
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "Test Model",
            provider: provider,
            modelIdentifier: "test/model-1",
            recommendedTag: role
        )
    }

    @Test
    func `THK probe passes connectivity and structured planning with ordered progress updates`() async {
        let model = Self.makeModel(role: .thinking)
        let streaming = StubStreamingClient { request in
            if request.messages.first?.content == "ping" {
                return StubStreamingClient.eventsStream([.textDelta("OK")])
            }
            return StubStreamingClient.eventsStream([
                .textDelta("1. Build the package with strict concurrency.\n2. Run Swift Testing suites.")
            ])
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-test-key"])
        )
        let progressBox = MutexBox<[ModelReadinessProbeProgress]>([])

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model)) { progress in
            progressBox.withLock { $0.append(progress) }
        }

        #expect(passport.status == .passed)
        #expect(passport.role == .thinking)
        #expect(passport.steps.map(\.kind) == [.connectivity, .structuredPlanning])
        #expect(passport.steps.allSatisfy { $0.status == .passed && $0.latencyMs != nil })
        #expect(streaming.callCount == 2)

        let updates = progressBox.withLock { $0 }
        #expect(updates.first?.steps.allSatisfy { $0.status == .pending } == true)
        #expect(updates.last?.isCompleted == true)
        #expect(updates.last?.passport == passport)
    }

    @Test
    func `DEC probe uses native Decisions API for OpenRouter and closed-set chat fallback for OpenAI`() async {
        let openRouterModel = Self.makeModel(role: .decision, provider: LLMProviderPreset.openRouter.rawValue)
        let decisionsClient = StubDecisionsClient()
        let streamingOpenRouter = StubStreamingClient { _ in
            StubStreamingClient.eventsStream([.textDelta("OK")])
        }
        let nativeService = ModelReadinessProbeService(
            streamingClient: streamingOpenRouter,
            decisionsClient: decisionsClient,
            keychainStore: InMemoryTestKeychainStore([openRouterModel.id: "sk-or-key"])
        )

        let nativePassport = await nativeService.runProbe(ModelReadinessProbeRequest(model: openRouterModel)) { _ in }
        #expect(nativePassport.status == .passed)
        #expect(decisionsClient.callCount == 2)
        #expect(streamingOpenRouter.callCount == 0)

        let geminiDecisionModel = Self.makeModel(role: .decision, provider: LLMProviderPreset.googleGemini.rawValue)
        let geminiDecisionsClient = StubDecisionsClient()
        let geminiStreaming = StubStreamingClient { _ in
            StubStreamingClient
                .failingStream(LLMRuntimeError.networkFailure(message: "HTTP 404: generateContent unsupported"))
        }
        let geminiService = ModelReadinessProbeService(
            streamingClient: geminiStreaming,
            decisionsClient: geminiDecisionsClient,
            keychainStore: InMemoryTestKeychainStore([geminiDecisionModel.id: "sk-gemini-key"])
        )
        let geminiPassport = await geminiService
            .runProbe(ModelReadinessProbeRequest(model: geminiDecisionModel)) { _ in }
        #expect(geminiPassport.status == .passed)
        #expect(geminiDecisionsClient.callCount == 2)
        #expect(geminiStreaming.callCount == 0)

        let openAIModel = Self.makeModel(role: .decision, provider: LLMProviderPreset.openAI.rawValue)
        let fallbackDecisions = StubDecisionsClient()
        let streamingOpenAI = StubStreamingClient { request in
            if request.messages.first?.content == "ping" {
                return StubStreamingClient.eventsStream([.textDelta("OK")])
            }
            return StubStreamingClient.eventsStream([.textDelta("ALLOW")])
        }
        let fallbackService = ModelReadinessProbeService(
            streamingClient: streamingOpenAI,
            decisionsClient: fallbackDecisions,
            keychainStore: InMemoryTestKeychainStore([openAIModel.id: "sk-openai-key"])
        )

        let fallbackPassport = await fallbackService.runProbe(ModelReadinessProbeRequest(model: openAIModel)) { _ in }
        #expect(fallbackPassport.status == .passed)
        #expect(fallbackDecisions.callCount == 0)
        #expect(streamingOpenAI.callCount == 2)
    }

    @Test
    func `EXC probe passes connectivity, tool schema compliance, and parallel tool calling`() async {
        let model = Self.makeModel(role: .execution)
        let streaming = StubStreamingClient { request in
            if request.tools.isEmpty {
                return StubStreamingClient.eventsStream([.textDelta("OK")])
            }
            if request.tools.count == 1 {
                return StubStreamingClient.eventsStream([
                    .toolCall(AgentToolCall(id: "c1", toolName: "read_file", argumentsJSON: #"{"path":"README.md"}"#))
                ])
            }
            return StubStreamingClient.eventsStream([
                .toolCall(AgentToolCall(id: "c2", toolName: "read_file", argumentsJSON: #"{"path":"README.md"}"#)),
                .toolCall(AgentToolCall(id: "c3", toolName: "search_codebase", argumentsJSON: #"{"query":"Probe"}"#))
            ])
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore()
        )

        let request = ModelReadinessProbeRequest(model: model, apiKeyOverride: "sk-override")
        let passport = await service.runProbe(request) { _ in }

        #expect(passport.status == .passed)
        #expect(passport.steps.map(\.kind) == [.connectivity, .toolSchemaCompliance, .parallelToolCalling])
        #expect(passport.steps.allSatisfy { $0.status == .passed })
    }

    @Test
    func `Missing API key preflight fails immediately without hitting network`() async {
        let model = Self.makeModel(role: .execution, provider: LLMProviderPreset.anthropic.rawValue)
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.eventsStream([.textDelta("OK")])
        }
        let decisions = StubDecisionsClient()
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: decisions,
            keychainStore: InMemoryTestKeychainStore()
        )

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model)) { _ in }

        #expect(passport.status == .failed)
        #expect(streaming.callCount == 0)
        #expect(decisions.callCount == 0)
        #expect(passport.steps.first?.failureCode == .missingAPIKey)
        #expect(passport.steps.allSatisfy { $0.status == .failed })
    }

    @Test
    func `Connectivity failure short-circuits remaining steps and redacts raw API key`() async {
        let secretKey = "sk-super-secret-value-123"
        let model = Self.makeModel(role: .execution)
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.failingStream(
                LLMRuntimeError.authenticationFailed(
                    modelTitle: model.title,
                    message: "Rejected key \(secretKey)"
                )
            )
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: secretKey])
        )

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model)) { _ in }

        #expect(passport.status == .failed)
        #expect(streaming.callCount == 1)
        #expect(passport.steps.count == 3)
        #expect(passport.steps[0].failureCode == .authenticationFailed)
        #expect(passport.steps[0].diagnosticDetail?.contains(secretKey) == false)
        #expect(passport.steps[1].status == .failed)
        #expect(passport.steps[2].status == .failed)
    }

    @Test
    func `EXC parallel tool calling with single valid tool call yields soft-gate warning`() async {
        let model = Self.makeModel(role: .execution)
        let streaming = StubStreamingClient { request in
            if request.tools.isEmpty {
                return StubStreamingClient.eventsStream([.textDelta("OK")])
            }
            return StubStreamingClient.eventsStream([
                .toolCall(AgentToolCall(id: "c1", toolName: "read_file", argumentsJSON: #"{"path":"README.md"}"#))
            ])
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-key"])
        )

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model)) { _ in }

        #expect(passport.status == .warning)
        #expect(passport.steps[0].status == .passed)
        #expect(passport.steps[1].status == .passed)
        #expect(passport.steps[2].status == .warning)
        #expect(passport.steps[2].failureCode == .missingParallelToolCalls)
    }

    @Test
    func `EXC tool schema compliance fails on invalid JSON arguments`() async {
        let model = Self.makeModel(role: .execution)
        let streaming = StubStreamingClient { request in
            if request.tools.isEmpty {
                return StubStreamingClient.eventsStream([.textDelta("OK")])
            }
            return StubStreamingClient.eventsStream([
                .toolCall(AgentToolCall(id: "bad", toolName: "read_file", argumentsJSON: "{not-json"))
            ])
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-key"])
        )

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model)) { _ in }

        #expect(passport.status == .failed)
        #expect(passport.steps[1].status == .failed)
        #expect(passport.steps[1].failureCode == .invalidToolArguments)
    }

    @Test
    func `Per-step timeout cancels hung stream and maps failure code to timeout`() async {
        let model = Self.makeModel(role: .thinking)
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.hangingStream()
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-key"]),
            timeoutSleep: { _ in
                try await Task.sleep(for: .milliseconds(30))
            }
        )

        let passport = await service.runProbe(ModelReadinessProbeRequest(model: model, timeoutSeconds: 1.0)) { _ in }

        #expect(passport.status == .failed)
        #expect(passport.steps[0].status == .failed)
        #expect(passport.steps[0].failureCode == .timeout)
    }

    @Test
    func `External task cancellation terminates probe cleanly with cancelled failure code`() async {
        let model = Self.makeModel(role: .thinking)
        let streaming = StubStreamingClient { _ in
            StubStreamingClient.hangingStream()
        }
        let service = ModelReadinessProbeService(
            streamingClient: streaming,
            decisionsClient: StubDecisionsClient(),
            keychainStore: InMemoryTestKeychainStore([model.id: "sk-key"])
        )

        let probeTask = Task {
            await service.runProbe(ModelReadinessProbeRequest(model: model, timeoutSeconds: 10.0)) { _ in }
        }
        try? await Task.sleep(for: .milliseconds(30))
        probeTask.cancel()
        let passport = await probeTask.value

        #expect(passport.status == .failed)
        #expect(passport.steps[0].failureCode == .cancelled)
    }
}

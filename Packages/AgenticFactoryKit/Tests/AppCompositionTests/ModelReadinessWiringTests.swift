// ABOUTME: AppCompositionTests/ModelReadinessWiringTests.swift
// ROLE: Интеграционные тесты склейки SettingsActionPort.runModelReadinessProbe с ModelReadinessProbeService вне @MainActor.
// BOUNDARIES: Изолированные временные каталоги профиля и UserDefaults; без реального Keychain и сетевых запросов.
// CONTEXT: Тестовый таргет AppCompositionTests пакета AgenticFactoryKit.

@testable import AppComposition
import Domain
import EngineRuntime
import Foundation
import PresentationState
import Synchronization
import Testing

private final nonisolated class OffMainThreadRecordingStreamingClient: LLMStreamingClientProtocol, Sendable {
    private let observedMainThreadFlags = Mutex<[Bool]>([])

    var observedMainThreadStates: [Bool] {
        observedMainThreadFlags.withLock { $0 }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let events = streamChatEvents(request: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        if case let .textDelta(chunk) = event {
                            continuation.yield(chunk)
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
        let isMain = Thread.isMainThread
        observedMainThreadFlags.withLock { $0.append(isMain) }
        let replyText = request.messages.first?.content == "ping"
            ? "OK"
            : "1. Compile target.\n2. Run tests."
        return AsyncThrowingStream { continuation in
            continuation.yield(.textDelta(replyText))
            continuation.finish()
        }
    }
}

private nonisolated struct StubWiringDecisionsClient: LLMDecisionsClientProtocol, Sendable {
    private static let stubInputTokens = 10

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        await Task.yield()
        return LLMDecisionsResponse(
            answers: [
                "probe_routing": .choice(selected: "ALLOW", probabilities: ["ALLOW": 1.0], confidence: 1.0)
            ],
            usage: LLMTokenUsage(inputTokens: Self.stubInputTokens, outputTokens: 0)
        )
    }
}

private final nonisolated class StubWiringKeychainStore: LLMKeychainStoring, Sendable {
    private let storage = Mutex<[UUID: String]>([:])

    init(_ initial: [UUID: String] = [:]) {
        storage.withLock { $0 = initial }
    }

    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        storage.withLock { $0[modelID] = apiKey }
    }

    func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        storage.withLock { $0[modelID] }
    }

    func deleteAPIKey(forModelID modelID: UUID) throws {
        storage.withLock { _ = $0.removeValue(forKey: modelID) }
    }
}

@Suite("Model Readiness AppComposition Wiring")
struct ModelReadinessWiringTests {
    @Test
    @MainActor
    func `SettingsActionPort wires live ModelReadinessProbeService and reports missing API key off main actor`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-readiness-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.readiness.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let services = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        let coordinator = WorkbenchCoordinatorBox()
        let settingsPort = LiveProjectsAndSettingsPorts.makeSettingsPort(services: services, coordinator: coordinator)

        let model = LLMModelDescriptor(
            title: "Cloud Model",
            provider: LLMProviderPreset.openAI.rawValue,
            modelIdentifier: "gpt-5",
            recommendedTag: .thinking
        )
        var receivedUpdates: [ModelReadinessProbeProgress] = []
        let passport = await settingsPort.runModelReadinessProbe(ModelReadinessProbeRequest(model: model)) { progress in
            receivedUpdates.append(progress)
        }

        #expect(passport.status == .failed)
        #expect(passport.steps.first?.failureCode == .missingAPIKey)
        #expect(receivedUpdates.count >= 2)
        #expect(receivedUpdates.last?.isCompleted == true)
        #expect(receivedUpdates.last?.passport == passport)
    }

    @Test
    @MainActor
    func `makeRunModelReadinessProbeHandler executes probe off main actor and delivers progress on MainActor`(
    ) async {
        let model = LLMModelDescriptor(
            title: "Thinking Probe Model",
            provider: LLMProviderPreset.openAI.rawValue,
            modelIdentifier: "gpt-5",
            recommendedTag: .thinking
        )
        let streamingClient = OffMainThreadRecordingStreamingClient()
        let probeService = ModelReadinessProbeService(
            streamingClient: streamingClient,
            decisionsClient: StubWiringDecisionsClient(),
            keychainStore: StubWiringKeychainStore([model.id: "sk-wiring-test"])
        )
        let handler = LiveProjectsAndSettingsPorts.makeRunModelReadinessProbeHandler(probeService: probeService)

        var progressSnapshots: [ModelReadinessProbeProgress] = []
        let passport = await handler(ModelReadinessProbeRequest(model: model)) { progress in
            progressSnapshots.append(progress)
        }

        #expect(passport.status == .passed)
        #expect(passport.steps.map(\.kind) == [.connectivity, .structuredPlanning])
        #expect(streamingClient.observedMainThreadStates == [false, false])
        #expect(progressSnapshots.first?.steps.allSatisfy { $0.status == .pending } == true)
        #expect(progressSnapshots.last?.isCompleted == true)
        #expect(progressSnapshots.last?.passport == passport)
    }
}

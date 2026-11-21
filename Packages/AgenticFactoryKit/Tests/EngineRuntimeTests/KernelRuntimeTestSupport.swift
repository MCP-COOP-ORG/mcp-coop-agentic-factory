// ABOUTME: EngineRuntimeTests/KernelRuntimeTestSupport.swift
// ROLE: Переиспользуемые изолированные фикстуры и потокобезопасные in-memory моки для тестов ядра, саб-агентов и фасадов оркестрации.
// BOUNDARIES: Без сетевых запросов и без GUI; временные папки гарантированно изолированы от пользовательского окружения.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation

struct SubagentTestEnvironment {
    let rootURL: URL
    let kernel: AgentKernel
    let keychain: InMemoryTestLLMKeychainStore
    let llmClient: ScriptedTestLLMClient
    let cancellationRegistry: AgentTurnCancellationRegistry
    let tracker: SubagentWorkingContextTracker

    static func make() throws -> Self {
        let rootURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let sessionsDir = rootURL.appendingPathComponent("sessions", isDirectory: true)
        let scratchDir = rootURL.appendingPathComponent("scratch", isDirectory: true)
        let telemetryDir = rootURL.appendingPathComponent("telemetry", isDirectory: true)
        let projectsDir = rootURL.appendingPathComponent("projects", isDirectory: true)

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsDir)
        let telemetryStore = JSONLTelemetryStore(sessionsRootURL: sessionsDir, telemetryRootURL: telemetryDir)
        let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchDir)
        let projectStore = ProjectConfigStore(projectsRootURL: projectsDir)
        let promptCache = BranchPromptCacheCoordinator()
        let readCache = ToolOutputReadCacheStore()
        let kernel = AgentKernel(
            scratchProvider: scratchProvider,
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: rootURL.appendingPathComponent(
                "snapshots",
                isDirectory: true
            )),
            sessionStore: sessionStore,
            projectConfigStore: projectStore,
            artifactStore: SessionArtifactStore(sessionsRootURL: sessionsDir),
            telemetryStore: telemetryStore,
            promptCacheCoordinator: promptCache,
            readCacheStore: readCache
        )
        return Self(
            rootURL: rootURL,
            kernel: kernel,
            keychain: InMemoryTestLLMKeychainStore(),
            llmClient: ScriptedTestLLMClient(),
            cancellationRegistry: AgentTurnCancellationRegistry(),
            tracker: SubagentWorkingContextTracker()
        )
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: rootURL)
    }
}

final class InMemoryTestLLMKeychainStore: LLMKeychainStoring, Sendable {
    private let storage = MutexBox<[UUID: String]>([:])

    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        storage.withLock { $0[modelID] = apiKey }
    }

    func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        storage.read { $0[modelID] }
    }

    func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = storage.withLock { $0.removeValue(forKey: modelID) }
    }
}

final class ScriptedTestLLMClient: LLMStreamingClientProtocol, LLMDecisionsClientProtocol, Sendable {
    private let scriptedStreams = MutexBox<[[LLMStreamEvent]]>([])
    private let recordedRequests = MutexBox<[LLMChatRequest]>([])

    func enqueueEvents(_ events: [LLMStreamEvent]) {
        scriptedStreams.withLock { $0.append(events) }
    }

    var capturedRequests: [LLMChatRequest] {
        recordedRequests.value
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let eventStream = streamChatEvents(request: request)
        return AsyncThrowingStream { continuation in
            Task {
                do {
                    for try await event in eventStream {
                        if case let .textDelta(delta) = event {
                            continuation.yield(delta)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private enum SupportMetrics {
        static let defaultInputTokens = 10
        static let defaultOutputTokens = 5
        static let decisionInputTokens = 12
        static let decisionOutputTokens = 6
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let events: [LLMStreamEvent] = scriptedStreams.withLock { queue in
            recordedRequests.withLock { $0.append(request) }
            guard !queue.isEmpty else {
                return [
                    .textDelta("Default scripted response"),
                    .usage(LLMTokenUsage(
                        inputTokens: SupportMetrics.defaultInputTokens,
                        outputTokens: SupportMetrics.defaultOutputTokens
                    ))
                ]
            }
            return queue.removeFirst()
        }
        return AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }

    // swiftlint:disable:next async_without_await
    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        LLMDecisionsResponse(
            answers: [:],
            usage: LLMTokenUsage(
                inputTokens: SupportMetrics.decisionInputTokens,
                outputTokens: SupportMetrics.decisionOutputTokens
            )
        )
    }
}

actor StubMCPSessionPool: MCPSessionPooling {
    private var snapshots: [String: MCPServerSessionSnapshot] = [:]
    private var activeRoots: [URL] = []

    func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async -> [String: MCPServerSessionSnapshot] {
        for server in servers where snapshots[server.id] == nil {
            let transport: HarnessMCPTransportKind = if case let .mcpServer(t, _) = server.payload {
                t
            } else {
                .stdio(command: "echo", args: [])
            }
            snapshots[server.id] = MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: transport,
                status: .connected(toolsCount: 0, resourcesCount: 0, promptsCount: 0)
            )
        }
        return snapshots
    }

    func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async -> MCPServerSessionSnapshot {
        let transport: HarnessMCPTransportKind = if case let .mcpServer(t, _) = server.payload {
            t
        } else {
            .stdio(command: "echo", args: [])
        }
        let snap = MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: transport,
            status: .connected(toolsCount: 1, resourcesCount: 1, promptsCount: 0)
        )
        snapshots[server.id] = snap
        return snap
    }

    // swiftlint:disable:next async_without_await
    func disconnectServer(serverID: String) async {
        snapshots.removeValue(forKey: serverID)
    }

    // swiftlint:disable:next async_without_await
    func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
        snapshots
    }

    func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async throws -> AgentToolExecutionOutput {
        AgentToolExecutionOutput(content: "mcp-ok:\(serverID):\(toolName)")
    }

    func readResource(
        serverID: String,
        uri: String,
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async throws -> MCPResourceReadPayload {
        MCPResourceReadPayload(
            serverID: serverID,
            uri: uri,
            suggestedFileName: "resource.md",
            mimeType: "text/markdown",
            data: Data("# MCP Resource Content\n".utf8)
        )
    }

    // swiftlint:disable:next async_without_await
    func updateActiveRoots(_ roots: [URL]) async {
        activeRoots = roots
    }

    // swiftlint:disable:next async_without_await
    func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) async {}
}

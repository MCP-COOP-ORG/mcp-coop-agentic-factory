// ABOUTME: EngineRuntimeTests/AgentKernelLifecycleAndUndoTests.swift
// ROLE: Юнит-тесты AgentKernel: жизненный цикл сессий, хуки, онлайн-ходы Loop/Graph, изоляция чекаута и откат Undo с чекпоинтами.
// BOUNDARIES: Без сетевых запросов и без GUI; тестирует чистую акторную машину состояний и JSONL-персистентность на временных папках.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Slice 2.7b — AgentKernel Lifecycle, Turn Execution, Checkout & Undo")
struct AgentKernelLifecycleAndUndoTests {
    private enum Fixtures {
        static let apiKey = "sk-test-kernel-key"
        static let provider = LLMProviderPreset.openAI.rawValue
        static let modelID = "gpt-4.1"
        static let modelTitle = "GPT-4.1"
        static let firstPrompt = "Implement greeting module"
        static let secondPrompt = "Refactor greeting module"
        static let blockedPrompt = "Forbidden operation"
        static let trackedFile = "Sources/Greeting.swift"
        static let newlyCreatedFile = "Sources/ExtraGenerated.swift"
        static let originalCode = "let greeting = \"hello\"\n"
        static let mutatedCode = "let greeting = \"mutated\"\n"
        static let extraCode = "let extra = true\n"
    }

    private static func makeKernel(
        rootURL: URL,
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        sessionStore: JSONLSessionEventStore
    ) -> AgentKernel {
        let sessionsDir = rootURL.appendingPathComponent("sessions", isDirectory: true)
        return AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: rootURL.appendingPathComponent(
                "scratch",
                isDirectory: true
            )),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: rootURL.appendingPathComponent(
                "snapshots",
                isDirectory: true
            )),
            hookDispatcher: hookDispatcher,
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: rootURL.appendingPathComponent(
                "projects",
                isDirectory: true
            )),
            artifactStore: SessionArtifactStore(sessionsRootURL: sessionsDir),
            telemetryStore: JSONLTelemetryStore(
                sessionsRootURL: sessionsDir,
                telemetryRootURL: rootURL.appendingPathComponent("telemetry", isDirectory: true)
            )
        )
    }

    @Test
    func `Bootstrap сессии, блокировка UserPromptSubmit-хуком и оффлайн-подтверждение с RuntimeDiagnosticCode`(
    ) async throws {
        let rootURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let hookDispatcher = ScriptedHookDispatcher()
        let sessionStore = JSONLSessionEventStore(
            sessionsRootURL: rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let kernel = Self.makeKernel(rootURL: rootURL, hookDispatcher: hookDispatcher, sessionStore: sessionStore)

        let authority = try await kernel.bootstrapSession()
        #expect(authority.mode.isScratch)
        let manifest = await kernel.manifest(for: authority.sessionID)
        #expect(manifest?.title == RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage)

        let allowed = try await kernel.submitUserPrompt(
            Fixtures.firstPrompt,
            sessionID: authority.sessionID,
            emitOfflineAcknowledgementLog: true
        )
        #expect(allowed.eventID != nil)
        #expect(allowed.decisions.allSatisfy { $0.isAllowed })

        hookDispatcher.blockNextUserPromptReason = "Policy denied"
        let blocked = try await kernel.submitUserPrompt(
            Fixtures.blockedPrompt,
            sessionID: authority.sessionID,
            emitOfflineAcknowledgementLog: true
        )
        #expect(blocked.eventID == nil)
        #expect(blocked.decisions.contains { !$0.isAllowed })

        await kernel.shutdown(autoCleanEmptyScratch: false)
        let restartedKernel = Self.makeKernel(rootURL: rootURL, sessionStore: sessionStore)
        let restoredAuthority = try await restartedKernel
            .restoreOrBootstrapSession(preferredSessionID: authority.sessionID)
        #expect(restoredAuthority.sessionID == authority.sessionID)

        let storedEvents = try await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .defaultRoot)
        let logMessages = storedEvents.compactMap { event -> String? in
            if case let .logEmitted(record) = event.payload {
                return record.message
            }
            return nil
        }
        #expect(!logMessages.contains(RuntimeDiagnosticCode.sessionStartScratchVerified.defaultTechnicalMessage))
        #expect(logMessages.contains(RuntimeDiagnosticCode.offlinePromptAcknowledged.defaultTechnicalMessage))
        #expect(hookDispatcher.dispatchedKinds.contains(.sessionStart))
        #expect(hookDispatcher.dispatchedKinds.contains(.userPromptSubmit))
    }

    @Test
    func `executeOnlineTurn исполняет режимы .loop и .graph, стримит чанки, пишет телеметрию и детерминированно вызывает Stop-хуки`(
    ) async throws {
        let rootURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let hookDispatcher = ScriptedHookDispatcher()
        let sessionStore = JSONLSessionEventStore(
            sessionsRootURL: rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let kernel = Self.makeKernel(rootURL: rootURL, hookDispatcher: hookDispatcher, sessionStore: sessionStore)
        let authority = try await kernel.bootstrapSession()

        let keychain = InMemoryTestLLMKeychainStore()
        let llmClient = ScriptedTestLLMClient()
        let cancellation = AgentTurnCancellationRegistry()
        let dispatcher = AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: MCPToolCallExecutor(sessionPool: StubMCPSessionPool())
        )
        let model = try makeTestOnlineModel(keychain: keychain)
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .defaultRoot,
            using: DefaultSystemHarnessProvider.shared,
            updatedAt: Date()
        )

        try await assertLoopTurnExecution(
            kernel: kernel,
            model: model,
            manifest: manifest,
            dispatcher: dispatcher,
            keychain: keychain,
            llmClient: llmClient,
            cancellation: cancellation,
            hookDispatcher: hookDispatcher
        )

        try await assertGraphTurnExecution(
            kernel: kernel,
            model: model,
            manifest: manifest,
            dispatcher: dispatcher,
            keychain: keychain,
            llmClient: llmClient,
            cancellation: cancellation
        )

        let telemetrySnapshots = await kernel.loadSessionTelemetrySnapshots(
            sessionID: authority.sessionID,
            agents: [.defaultRoot]
        )
        let rootTelemetry = try #require(telemetrySnapshots[.defaultRoot])
        #expect(rootTelemetry.turns.count == 2)
    }

    private func makeTestOnlineModel(keychain: InMemoryTestLLMKeychainStore) throws -> LLMModelDescriptor {
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        try keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        return model
    }

    // swiftlint:disable:next function_parameter_count
    private func assertLoopTurnExecution(
        kernel: AgentKernel,
        model: LLMModelDescriptor,
        manifest: AgentManifestDescriptor,
        dispatcher: AgentToolDispatcher,
        keychain: InMemoryTestLLMKeychainStore,
        llmClient: ScriptedTestLLMClient,
        cancellation: AgentTurnCancellationRegistry,
        hookDispatcher: ScriptedHookDispatcher
    ) async throws {
        let sessionID = try #require(await kernel.sessions.keys.first)
        _ = try await kernel.submitUserPrompt(
            Fixtures.firstPrompt,
            sessionID: sessionID,
            emitOfflineAcknowledgementLog: false
        )
        llmClient.enqueueEvents([
            .textDelta("Loop answer "),
            .textDelta("complete."),
            .usage(LLMTokenUsage(inputTokens: 60, outputTokens: 18))
        ])

        let streamedChunks = MutexBox<[String]>([])
        let telemetryRunningFlags = MutexBox<[Bool]>([])
        let callbacks = AgentKernelTurnCallbacks(
            onChunkEmitted: { _, chunk in streamedChunks.withLock { $0.append(chunk) } },
            onTelemetryUpdated: { summary in telemetryRunningFlags.withLock { $0.append(summary != nil) } }
        )

        let loopResult = try await kernel.executeOnlineTurn(
            AgentKernelOnlineTurnRequest(
                sessionID: sessionID,
                engineeringMode: .loop,
                thinkingChain: [model],
                fallbackPromptText: Fixtures.firstPrompt,
                manifest: manifest
            ),
            toolDispatcher: dispatcher,
            keychainStore: keychain,
            llmClient: llmClient,
            decisionsClient: llmClient,
            cancellationRegistry: cancellation,
            callbacks: callbacks
        )
        #expect(loopResult.wasCancelled == false)
        #expect(streamedChunks.value.joined() == "Loop answer complete.")
        #expect(telemetryRunningFlags.value.first == true)
        #expect(telemetryRunningFlags.value.last == false)
        #expect(hookDispatcher.dispatchedKinds.last == AgentHookEventKind.stop)
    }

    // swiftlint:disable:next function_parameter_count
    private func assertGraphTurnExecution(
        kernel: AgentKernel,
        model: LLMModelDescriptor,
        manifest: AgentManifestDescriptor,
        dispatcher: AgentToolDispatcher,
        keychain: InMemoryTestLLMKeychainStore,
        llmClient: ScriptedTestLLMClient,
        cancellation: AgentTurnCancellationRegistry
    ) async throws {
        let sessionID = try #require(await kernel.sessions.keys.first)
        _ = try await kernel.submitUserPrompt(
            Fixtures.secondPrompt,
            sessionID: sessionID,
            emitOfflineAcknowledgementLog: false
        )
        llmClient.enqueueEvents([
            .textDelta("Graph architecture verified."),
            .usage(LLMTokenUsage(inputTokens: 90, outputTokens: 22))
        ])

        let graphResult = try await kernel.executeOnlineTurn(
            AgentKernelOnlineTurnRequest(
                sessionID: sessionID,
                engineeringMode: .graph,
                thinkingChain: [model],
                executionChain: [model],
                fallbackPromptText: Fixtures.secondPrompt,
                manifest: manifest
            ),
            toolDispatcher: dispatcher,
            keychainStore: keychain,
            llmClient: llmClient,
            decisionsClient: llmClient,
            cancellationRegistry: cancellation
        )
        #expect(graphResult.wasCancelled == false)
        if case let .succeeded(text, _, _, _) = graphResult.outcome {
            #expect(text == "Graph architecture verified.")
        } else {
            Issue.record("Expected succeeded outcome in .graph mode")
        }
    }

    @Test
    func `Чекпоинты файлов и rollbackToUserPrompt восстанавливают диск, усекают JSONL, телеметрию и каскадно события саб-агентов`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let trackedURL = authority.rootDirectoryURL.appendingPathComponent(Fixtures.trackedFile)
        let extraURL = authority.rootDirectoryURL.appendingPathComponent(Fixtures.newlyCreatedFile)
        try FileManager.default.createDirectory(
            at: trackedURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Fixtures.originalCode.utf8).write(to: trackedURL)

        // Ход 1 (останется в истории)
        let turn1 = try await env.kernel.submitUserPrompt(
            Fixtures.firstPrompt,
            sessionID: authority.sessionID,
            emitOfflineAcknowledgementLog: false
        )
        let turn1ID = try #require(turn1.eventID)
        try await env.kernel.recordAgentResponse("First turn done", sessionID: authority.sessionID)

        // Ход 2 (будет отменён вместе с мутациями файлов, телеметрией и спавном implementer-1)
        let turn2 = try await env.kernel.submitUserPrompt(
            Fixtures.secondPrompt,
            sessionID: authority.sessionID,
            emitOfflineAcknowledgementLog: false
        )
        let turn2ID = try #require(turn2.eventID)

        try await env.kernel.captureFileCheckpointIfNeeded(
            sessionID: authority.sessionID, forTurnUserEventID: turn2ID, relativePath: Fixtures.trackedFile
        )
        try await env.kernel.captureFileCheckpointIfNeeded(
            sessionID: authority.sessionID, forTurnUserEventID: turn2ID, relativePath: Fixtures.newlyCreatedFile
        )
        try Data(Fixtures.mutatedCode.utf8).write(to: trackedURL)
        try Data(Fixtures.extraCode.utf8).write(to: extraURL)

        let implementerID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let delegation = AgentDelegationSpec(
            targetAgentID: implementerID, roleSlug: "implementer", objective: "Subagent work during turn 2"
        )
        _ = try await env.kernel.recordSubagentDelegationStart(
            sessionID: authority.sessionID,
            request: delegation, formattedPrompt: delegation.objective
        )
        try await env.kernel.recordTelemetryStep(makeTurn2TelemetryStep(
            sessionID: authority.sessionID, turnID: turn2ID
        ))
        try await env.kernel.recordAgentResponse("Second turn mutated files", sessionID: authority.sessionID)

        // Откат хода 2 с возвратом файлов на диске.
        try await env.kernel.rollbackToUserPrompt(
            sessionID: authority.sessionID,
            eventID: turn2ID,
            revertFileChanges: true
        )

        try await assertRollbackPersistence(
            env: env,
            sessionID: authority.sessionID,
            trackedURL: trackedURL,
            extraURL: extraURL,
            turnIDs: (turn1ID, turn2ID)
        )
    }

    private func assertRollbackPersistence(
        env: SubagentTestEnvironment,
        sessionID: UUID,
        trackedURL: URL,
        extraURL: URL,
        turnIDs: (turn1ID: UUID, turn2ID: UUID)
    ) async throws {
        let restoredText = try String(contentsOf: trackedURL, encoding: .utf8)
        #expect(restoredText == Fixtures.originalCode)
        #expect(FileManager.default.fileExists(atPath: extraURL.path) == false)

        let remainingRootEvents = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionID,
            actorTag: .defaultRoot
        )
        #expect(remainingRootEvents.contains { $0.id == turnIDs.turn1ID })
        #expect(!remainingRootEvents.contains { $0.id == turnIDs.turn2ID })

        let remainingSubEvents = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionID,
            actorTag: AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        )
        #expect(remainingSubEvents.isEmpty)

        let telemetryAfterUndo = await env.kernel.loadSessionTelemetrySnapshots(
            sessionID: sessionID,
            agents: [.defaultRoot]
        )
        #expect(telemetryAfterUndo[.defaultRoot]?.turns.isEmpty == true)
    }

    private func makeTurn2TelemetryStep(sessionID: UUID, turnID: UUID) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            projectID: nil, projectName: "Scratch", sessionID: sessionID, turnID: turnID, turnIndex: 2,
            promptPreview: Fixtures.secondPrompt, stepIndex: 1, agentActor: .defaultRoot,
            engineeringMode: .loop, moduleKind: .thinking, providerKind: Fixtures.provider,
            modelID: Fixtures.modelID, modelDisplayName: Fixtures.modelTitle,
            usage: LLMTokenUsage(inputTokens: 50, outputTokens: 10),
            systemPromptTokens: 20, declaredToolCount: 0, toolCallsEmittedCount: 0,
            ttftMilliseconds: 10, durationMilliseconds: 25, finishStatus: .completed
        )
    }

    @Test
    func `Продвижение Scratch -> Project и переключение Direct Checkout <-> Isolated Snapshot эмитируют RuntimeDiagnosticCode`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let scratchAuthority = try await env.kernel.bootstrapSession()
        try Data(Fixtures.originalCode.utf8).write(
            to: scratchAuthority.rootDirectoryURL.appendingPathComponent("Draft.swift")
        )

        let projectDir = env.rootURL.appendingPathComponent("TargetProject", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)

        let promotedAuthority = try await env.kernel.promoteCurrentScratchSession(
            sessionID: scratchAuthority.sessionID,
            to: projectDir
        )
        #expect(!promotedAuthority.mode.isScratch)
        #expect(FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("Draft.swift").path))

        // Переключение в изолированный снапшот (APFS CoW / worktree) и обратно в живой чекаут проекта.
        let isolatedAuthority = try await env.kernel.setSessionIsolationMode(
            .isolatedSnapshot,
            sessionID: scratchAuthority.sessionID
        )
        #expect(isolatedAuthority.checkoutContext?.isolationMode == WorkspaceIsolationMode.isolatedSnapshot)
        #expect(isolatedAuthority.rootDirectoryURL.standardizedFileURL != projectDir.standardizedFileURL)

        let directAuthority = try await env.kernel.setSessionIsolationMode(
            .directCheckout,
            sessionID: scratchAuthority.sessionID
        )
        #expect(directAuthority.checkoutContext?.isolationMode == WorkspaceIsolationMode.directCheckout)
        #expect(directAuthority.rootDirectoryURL.standardizedFileURL == projectDir.standardizedFileURL)

        let events = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: scratchAuthority.sessionID,
            actorTag: .defaultRoot
        )
        let logs = events.compactMap { event -> String? in
            if case let .logEmitted(record) = event.payload {
                return record.message
            }
            return nil
        }
        #expect(logs
            .contains(RuntimeDiagnosticCode.worktreeIsolationActivated(path: isolatedAuthority.rootDirectoryPath)
                .defaultTechnicalMessage))
        #expect(logs
            .contains(RuntimeDiagnosticCode.directCheckoutRestored(path: directAuthority.rootDirectoryPath)
                .defaultTechnicalMessage))
    }
}

private final class ScriptedHookDispatcher: AgentHookDispatching, Sendable {
    private let state = MutexBox<(kinds: [AgentHookEventKind], blockReason: String?)>(([], nil))

    var dispatchedKinds: [AgentHookEventKind] {
        state.read { $0.kinds }
    }

    var blockNextUserPromptReason: String? {
        get { state.read { $0.blockReason } }
        set { state.withLock { $0.blockReason = newValue } }
    }

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
        // swiftlint:disable:next async_without_await
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        let blockReason: String? = state.withLock { box in
            box.kinds.append(payload.eventKind)
            if payload.eventKind == .userPromptSubmit, let reason = box.blockReason {
                box.blockReason = nil
                return reason
            }
            return nil
        }
        if let blockReason {
            return [AgentHookDecision(
                hookID: "test-blocker",
                eventKind: payload.eventKind,
                verdict: .block,
                reason: blockReason
            )]
        }
        return [AgentHookDecision(hookID: "test-allow", eventKind: payload.eventKind, verdict: .allow)]
    }
}

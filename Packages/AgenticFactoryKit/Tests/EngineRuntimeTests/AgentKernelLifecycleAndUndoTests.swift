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
        let sessionsDir = rootURL.appendingPathComponent("sessions", isDirectory: true)
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsDir)
        let kernel = AgentKernel(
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

        let authority = try await kernel.bootstrapSession()
        #expect(authority.mode.isScratch)
        let manifest = await kernel.currentManifest
        #expect(manifest?.title == RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage)

        // Разрешённый оффлайн-промпт сохраняется в JSONL, авто-обновляет заголовок и пишет offlinePromptAcknowledged.
        let allowed = try await kernel.submitUserPrompt(Fixtures.firstPrompt, emitOfflineAcknowledgementLog: true)
        #expect(allowed.eventID != nil)
        #expect(allowed.decisions.allSatisfy { $0.isAllowed })

        // Блокирующий UserPromptSubmit-хук останавливает запись пользовательского промпта.
        hookDispatcher.blockNextUserPromptReason = "Policy denied"
        let blocked = try await kernel.submitUserPrompt(Fixtures.blockedPrompt, emitOfflineAcknowledgementLog: true)
        #expect(blocked.eventID == nil)
        #expect(blocked.decisions.contains { !$0.isAllowed })

        // Проверка идемпотентного restoreOrBootstrapSession на новом экземпляре AgentKernel с реальным
        // HookPipelineDispatcher.
        await kernel.shutdown(autoCleanEmptyScratch: false)
        let restartedKernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: rootURL.appendingPathComponent(
                "scratch",
                isDirectory: true
            )),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: rootURL.appendingPathComponent(
                "snapshots",
                isDirectory: true
            )),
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
        let restoredAuthority = try await restartedKernel
            .restoreOrBootstrapSession(preferredSessionID: authority.sessionID)
        #expect(restoredAuthority.sessionID == authority.sessionID)

        let storedEvents = try await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .mainAgent)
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
        let sessionsDir = rootURL.appendingPathComponent("sessions", isDirectory: true)
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsDir)
        let telemetryStore = JSONLTelemetryStore(
            sessionsRootURL: sessionsDir,
            telemetryRootURL: rootURL.appendingPathComponent("telemetry", isDirectory: true)
        )
        let kernel = AgentKernel(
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
            telemetryStore: telemetryStore
        )

        let authority = try await kernel.bootstrapSession()
        let keychain = InMemoryTestLLMKeychainStore()
        let llmClient = ScriptedTestLLMClient()
        let cancellation = AgentTurnCancellationRegistry()
        let dispatcher = AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: MCPToolCallExecutor(sessionPool: StubMCPSessionPool())
        )

        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        try keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .mainAgent,
            using: DefaultSystemHarnessProvider.shared,
            updatedAt: Date()
        )

        // 1. Онлайн-ход в режиме .loop
        _ = try await kernel.submitUserPrompt(Fixtures.firstPrompt, emitOfflineAcknowledgementLog: false)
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

        // 2. Онлайн-ход в режиме .graph ([THK] без делегации в [EXC] напрямую завершает ответ)
        _ = try await kernel.submitUserPrompt(Fixtures.secondPrompt, emitOfflineAcknowledgementLog: false)
        llmClient.enqueueEvents([
            .textDelta("Graph architecture verified."),
            .usage(LLMTokenUsage(inputTokens: 90, outputTokens: 22))
        ])

        let graphResult = try await kernel.executeOnlineTurn(
            AgentKernelOnlineTurnRequest(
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

        let telemetrySnapshots = await kernel.loadSessionTelemetrySnapshots(
            sessionID: authority.sessionID,
            agents: [.mainAgent]
        )
        let maTelemetry = try #require(telemetrySnapshots[.mainAgent])
        #expect(maTelemetry.turns.count == 2)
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
        let turn1 = try await env.kernel.submitUserPrompt(Fixtures.firstPrompt, emitOfflineAcknowledgementLog: false)
        let turn1ID = try #require(turn1.eventID)
        try await env.kernel.recordAgentResponse("First turn done")

        // Ход 2 (будет отменён вместе с мутациями файлов, телеметрией и спавном SA-1)
        let turn2 = try await env.kernel.submitUserPrompt(Fixtures.secondPrompt, emitOfflineAcknowledgementLog: false)
        let turn2ID = try #require(turn2.eventID)

        try await env.kernel.captureFileCheckpointIfNeeded(
            forTurnUserEventID: turn2ID,
            relativePath: Fixtures.trackedFile
        )
        try await env.kernel.captureFileCheckpointIfNeeded(
            forTurnUserEventID: turn2ID,
            relativePath: Fixtures.newlyCreatedFile
        )
        try Data(Fixtures.mutatedCode.utf8).write(to: trackedURL)
        try Data(Fixtures.extraCode.utf8).write(to: extraURL)

        let delegation = SubagentDelegationRequest(
            targetAgent: .subAgent(index: 1),
            roleSlug: "implementer",
            objective: "Subagent work during turn 2"
        )
        _ = try await env.kernel.recordSubagentDelegationStart(
            request: delegation,
            formattedPrompt: delegation.objective
        )
        try await env.kernel.recordTelemetryStep(AgentTelemetryStepRecord(
            projectID: nil,
            projectName: "Scratch",
            sessionID: authority.sessionID,
            turnID: turn2ID,
            turnIndex: 2,
            promptPreview: Fixtures.secondPrompt,
            stepIndex: 1,
            agentActor: .mainAgent,
            engineeringMode: .loop,
            moduleKind: .thinking,
            providerKind: Fixtures.provider,
            modelID: Fixtures.modelID,
            modelDisplayName: Fixtures.modelTitle,
            usage: LLMTokenUsage(inputTokens: 50, outputTokens: 10),
            systemPromptTokens: 20,
            declaredToolCount: 0,
            toolCallsEmittedCount: 0,
            ttftMilliseconds: 10,
            durationMilliseconds: 25,
            finishStatus: .completed
        ))
        try await env.kernel.recordAgentResponse("Second turn mutated files")

        // Откат хода 2 с возвратом файлов на диске.
        try await env.kernel.rollbackToUserPrompt(eventID: turn2ID, revertFileChanges: true)

        let restoredText = try String(contentsOf: trackedURL, encoding: .utf8)
        #expect(restoredText == Fixtures.originalCode)
        #expect(FileManager.default.fileExists(atPath: extraURL.path) == false)

        let remainingMAEvents = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: authority.sessionID,
            actorTag: .mainAgent
        )
        #expect(remainingMAEvents.contains { $0.id == turn1ID })
        #expect(!remainingMAEvents.contains { $0.id == turn2ID })

        let remainingSAEvents = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: authority.sessionID,
            actorTag: .subAgent(index: 1)
        )
        #expect(remainingSAEvents.isEmpty)

        let telemetryAfterUndo = await env.kernel.loadSessionTelemetrySnapshots(
            sessionID: authority.sessionID,
            agents: [.mainAgent]
        )
        #expect(telemetryAfterUndo[.mainAgent]?.turns.isEmpty == true)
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

        let promotedAuthority = try await env.kernel.promoteCurrentScratchSession(to: projectDir)
        #expect(!promotedAuthority.mode.isScratch)
        #expect(FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("Draft.swift").path))

        // Переключение в изолированный снапшот (APFS CoW / worktree) и обратно в живой чекаут проекта.
        let isolatedAuthority = try await env.kernel.setSessionIsolationMode(.isolatedSnapshot)
        #expect(isolatedAuthority.checkoutContext?.isolationMode == WorkspaceIsolationMode.isolatedSnapshot)
        #expect(isolatedAuthority.rootDirectoryURL.standardizedFileURL != projectDir.standardizedFileURL)

        let directAuthority = try await env.kernel.setSessionIsolationMode(.directCheckout)
        #expect(directAuthority.checkoutContext?.isolationMode == WorkspaceIsolationMode.directCheckout)
        #expect(directAuthority.rootDirectoryURL.standardizedFileURL == projectDir.standardizedFileURL)

        let events = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: scratchAuthority.sessionID,
            actorTag: .mainAgent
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

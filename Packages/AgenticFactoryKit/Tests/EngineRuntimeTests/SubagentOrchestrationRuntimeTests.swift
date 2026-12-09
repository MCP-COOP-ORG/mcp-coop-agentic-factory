// ABOUTME: EngineRuntimeTests/SubagentOrchestrationRuntimeTests.swift
// ROLE: Юнит-тесты отряда резидентных саб-агентов: реестра отмен, форматтера памяти, трекера контекста и SubagentOrchestrationService.
// BOUNDARIES: Без сетевых запросов и без GUI; использует временные директории на диске и потокобезопасные in-memory моки.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Slice 2.7b — Subagent Orchestration & Cancellation Runtime")
struct SubagentOrchestrationRuntimeTests {
    private enum Fixtures {
        static let apiKey = "sk-test-subagent-key"
        static let provider = LLMProviderPreset.openAI.rawValue
        static let modelID = "gpt-4.1-mini"
        static let modelTitle = "GPT-4.1 Mini"
        static let explorerSlug = "explorer"
        static let implementerSlug = "implementer"
        static let unknownSlug = "nonexistent_worker"
        static let rootAgentCode = AgentInstanceID.defaultRoot.code
        static let sampleObjective = "Inspect architecture of Kernel runtime"
        static let sampleNodeModRuntime = "mod-core-runtime"
        static let sampleNodeModSandbox = "mod-core-sandbox"
        static let sampleFilePath = "Sources/SampleFile.swift"
        static let sampleFileContent = "struct SampleFile { let version = 1 }\n"
        static let callIDOne = "call_sub_1"
        static let callIDTwo = "call_sub_2"
        static let cancelledFallback = "cancelled-by-user"
        static let footprintOpeningTag = "<subagent_memory_footprint>"
    }

    @Test
    func `NonisolatedStepIndexCounter выдаёт строго монотонные индексы при конкурентном доступе`() async {
        let counter = NonisolatedStepIndexCounter()
        let values = await withTaskGroup(of: Int.self, returning: [Int].self) { group in
            for _ in 0 ..< 24 {
                group.addTask { counter.next() }
            }
            var collected: [Int] = []
            for await item in group {
                collected.append(item)
            }
            return collected.sorted()
        }
        #expect(values == Array(1 ... 24))
    }

    @Test
    func `AgentTurnCancellationRegistry поддерживает гранулярный Stop саб-агента и каскадный Stop от Coordinator`(
    ) async {
        let registry = AgentTurnCancellationRegistry()
        let sessionID = UUID()
        let explorerID = AgentInstanceID(roleSlug: Fixtures.explorerSlug, ordinal: 1)
        let architectID = AgentInstanceID(roleSlug: "architect", ordinal: 1)

        let startedGate = MutexBox<Set<AgentInstanceID>>([])
        async let explorerOutcome = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: explorerID,
            operation: {
                _ = startedGate.withLock { $0.insert(explorerID) }
                try? await Task.sleep(for: .seconds(5))
                return "explorer-completed"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        async let architectOutcome = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: architectID,
            operation: {
                _ = startedGate.withLock { $0.insert(architectID) }
                try? await Task.sleep(for: .milliseconds(120))
                return "architect-completed"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        while startedGate.read({ $0.count < 2 }) {
            await Task.yield()
        }
        registry.cancelAgent(sessionID: sessionID, actorTag: explorerID)

        let first = await explorerOutcome
        let second = await architectOutcome
        #expect(first.wasCancelled == true)
        #expect(first.value == Fixtures.cancelledFallback)
        #expect(second.wasCancelled == false)
        #expect(second.value == "architect-completed")

        await assertCascadeStopFromRootAgent(registry: registry, sessionID: sessionID, explorerID: explorerID)
    }

    private func assertCascadeStopFromRootAgent(
        registry: AgentTurnCancellationRegistry,
        sessionID: UUID,
        explorerID: AgentInstanceID
    ) async {
        let cascadeStarted = MutexBox<Set<AgentInstanceID>>([])
        async let rootCascade = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            operation: {
                _ = cascadeStarted.withLock { $0.insert(.defaultRoot) }
                try? await Task.sleep(for: .seconds(60))
                return "root-ok"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )
        async let subCascade = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: explorerID,
            operation: {
                _ = cascadeStarted.withLock { $0.insert(explorerID) }
                try? await Task.sleep(for: .seconds(60))
                return "sub-ok"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        while cascadeStarted.read({ $0.count < 2 }) {
            await Task.yield()
        }
        registry.cancelAgent(sessionID: sessionID, actorTag: .defaultRoot)

        let rootRes = await rootCascade
        let subRes = await subCascade
        #expect(rootRes.wasCancelled == true)
        #expect(subRes.wasCancelled == true)
        #expect(registry.activeAgents(in: sessionID).isEmpty)
    }

    @Test
    func `SubagentMemoryFootprintFormatter рендерит дедуплицированный <subagent_memory_footprint>`() {
        let snapshot = SubagentWorkingContextSnapshot(
            activeBrief: Fixtures.sampleObjective,
            recommendedNodeIDs: [Fixtures.sampleNodeModRuntime],
            queriedNodeIDs: [Fixtures.sampleNodeModRuntime, Fixtures.sampleNodeModSandbox],
            touchedFiles: [
                SubagentTouchedFileEntry(relativePath: "Sources/A.swift", wasModified: false, estimatedTokens: 40),
                SubagentTouchedFileEntry(relativePath: "Sources/B.swift", wasModified: true, estimatedTokens: 80)
            ],
            estimatedWindowTokens: 1240
        )

        let roleSpec = DefaultSystemHarnessProvider.shared.roleSpec(forRoleSlug: Fixtures.explorerSlug)
        let warmBlock = SubagentMemoryFootprintFormatter.format(
            roleSpec: roleSpec,
            state: .standby,
            snapshot: snapshot,
            isKVCacheWarm: true
        )
        #expect(warmBlock.contains(Fixtures.footprintOpeningTag))
        #expect(warmBlock.contains(roleSpec.displayName))
        #expect(warmBlock.contains("standby"))
        #expect(warmBlock.contains("\(Fixtures.sampleNodeModRuntime), \(Fixtures.sampleNodeModSandbox)"))
        #expect(warmBlock.contains("Sources/A.swift (read), Sources/B.swift (modified)"))

        let combined = SubagentMemoryFootprintFormatter.appendFootprint(warmBlock, to: "Summary report")
        #expect(combined.hasPrefix("Summary report\n\n\(Fixtures.footprintOpeningTag)"))
    }

    @Test
    func `SubagentWorkingContextTracker отслеживает чтение/запись, сброс в Sleep и реконструкцию из JSONL`() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent(Fixtures.sampleFilePath)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Fixtures.sampleFileContent.utf8).write(to: fileURL)

        let sessionID = UUID()
        let explorerID = AgentInstanceID(roleSlug: Fixtures.explorerSlug, ordinal: 1)
        let tracker = SubagentWorkingContextTracker()

        assertLiveTrackerReadWriteAndSleep(
            tracker: tracker,
            sessionID: sessionID,
            agentID: explorerID,
            tempDir: tempDir
        )

        let events = makeSubagentReconstructionEvents(sessionID: sessionID, agentID: explorerID)
        tracker.reconstructSession(
            sessionID: sessionID,
            declaredAgents: DefaultSystemHarnessProvider.shared.declaredSquadAgents,
            eventsByAgent: [explorerID: events],
            telemetryByAgent: [:],
            activeExecutingAgents: [],
            workspaceRootURL: tempDir,
            contextGraph: .empty
        )
        let reconstructed = tracker.workingContextSnapshot(sessionID: sessionID, actorTag: explorerID)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: explorerID) == SubagentLifecycleState.standby)
        #expect(reconstructed.activeBrief == Fixtures.sampleObjective)
        #expect(reconstructed.recommendedNodeIDs == [Fixtures.sampleNodeModSandbox])
        #expect(reconstructed.touchedFiles.map { $0.relativePath } == [Fixtures.sampleFilePath])
    }

    private func assertLiveTrackerReadWriteAndSleep(
        tracker: SubagentWorkingContextTracker,
        sessionID: UUID,
        agentID: AgentInstanceID,
        tempDir: URL
    ) {
        let request = AgentDelegationSpec(
            targetAgentID: agentID,
            roleSlug: Fixtures.implementerSlug,
            objective: Fixtures.sampleObjective,
            targetContextNodeIDs: [Fixtures.sampleNodeModRuntime],
            allowedRelativePaths: ["Sources"],
            resetContext: false
        )
        _ = tracker.recordDelegationStarted(
            sessionID: sessionID,
            request: request,
            resolvedRecommendedNodeIDs: [Fixtures.sampleNodeModRuntime],
            estimatedInitialTokens: 64
        )
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: agentID) == SubagentLifecycleState.working)

        tracker.recordToolCallCompleted(
            sessionID: sessionID, actorTag: agentID,
            call: AgentToolCall(
                id: Fixtures.callIDOne, toolName: AgentToolTokens.readFileToolName,
                argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
            ),
            result: AgentToolResult(
                toolCallID: Fixtures.callIDOne, toolName: AgentToolTokens.readFileToolName,
                content: Fixtures.sampleFileContent
            ),
            workspaceRootURL: tempDir, contextGraph: .empty
        )
        tracker.recordToolCallCompleted(
            sessionID: sessionID, actorTag: agentID,
            call: AgentToolCall(
                id: Fixtures.callIDTwo, toolName: AgentToolTokens.editFileToolName,
                argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
            ),
            result: AgentToolResult(
                toolCallID: Fixtures.callIDTwo, toolName: AgentToolTokens.editFileToolName,
                content: "Edited", modifiedRelativePaths: [Fixtures.sampleFilePath]
            ),
            workspaceRootURL: tempDir, contextGraph: .empty
        )

        let workingSnap = tracker.workingContextSnapshot(sessionID: sessionID, actorTag: agentID)
        #expect(workingSnap.touchedFiles.count == 1)
        #expect(workingSnap.touchedFiles.first?.wasModified == true)
        #expect(tracker.scopedNodeIDs(sessionID: sessionID, actorTag: agentID) == [Fixtures.sampleNodeModRuntime])

        tracker.recordStepWindowTokens(sessionID: sessionID, actorTag: agentID, totalWindowTokens: 320)
        let finishedSnap = tracker.recordDelegationFinished(
            sessionID: sessionID,
            actorTag: agentID,
            finalState: .standby
        )
        #expect(finishedSnap.estimatedWindowTokens == 320)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: agentID) == SubagentLifecycleState.standby)

        tracker.resetSubagentToSleep(sessionID: sessionID, actorTag: agentID)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: agentID) == SubagentLifecycleState.sleeping)
        #expect(tracker.workingContextSnapshot(sessionID: sessionID, actorTag: agentID).isEmpty)
    }

    private func makeSubagentReconstructionEvents(sessionID: UUID, agentID: AgentInstanceID) -> [AgentSessionEvent] {
        [
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .userPromptSubmitted(
                    promptPreview: "Old task\n[Scoped .context/ Nodes]: old-node",
                    blobReference: nil
                )
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .subagentStateChanged(state: .sleeping, resetMemory: true)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .subagentSpawned(contextSlice: SubagentContextSlice(
                    parentSessionID: sessionID,
                    parentEventID: UUID(),
                    agentID: agentID,
                    taskGoal: Fixtures.sampleObjective,
                    targetContextNodeIDs: [Fixtures.sampleNodeModSandbox]
                ))
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .userPromptSubmitted(
                    promptPreview: "\(Fixtures.sampleObjective)\n[Scoped .context/ Nodes]: \(Fixtures.sampleNodeModSandbox)",
                    blobReference: nil
                )
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .agentResponseEmitted(
                    responsePreview: "Done",
                    blobReference: nil,
                    steps: [
                        ConversationAgentStepItem(
                            kind: .tool(.readFile),
                            title: "Read",
                            filePath: Fixtures.sampleFilePath,
                            status: .succeeded
                        )
                    ]
                )
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: agentID,
                payload: .subagentStateChanged(state: .standby, resetMemory: false)
            )
        ]
    }

    @Test
    func `SubagentOrchestrationService валидирует роли, снимает право записи у Explorer и возвращает Standby-отчёт`(
    ) async throws {
        let harness = try SubagentTestEnvironment.make()
        defer { harness.cleanup() }

        let authority = try await harness.kernel.bootstrapSession()
        let sampleFileURL = authority.rootDirectoryURL.appendingPathComponent(Fixtures.sampleFilePath)
        try FileManager.default.createDirectory(
            at: sampleFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Fixtures.sampleFileContent.utf8).write(to: sampleFileURL)

        let streamEventsCount = MutexBox<Int>(0)
        let service = try makeExplorerOrchestrationService(harness: harness, streamEventsCount: streamEventsCount)
        let parentContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )

        let rejectedRoot = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDOne, rawAgentIdentifier: Fixtures.rootAgentCode,
                objective: Fixtures.sampleObjective, targetContextNodeIDs: [],
                allowedRelativePaths: [], resetContext: false, parentContext: parentContext
            )
        )
        #expect(rejectedRoot.isError == true)

        let rejectedUnknown = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDTwo, rawAgentIdentifier: Fixtures.unknownSlug,
                objective: Fixtures.sampleObjective, targetContextNodeIDs: [],
                allowedRelativePaths: [], resetContext: false, parentContext: parentContext
            )
        )
        #expect(rejectedUnknown.isError == true)

        let explorerResult = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDOne, rawAgentIdentifier: Fixtures.explorerSlug,
                objective: Fixtures.sampleObjective, targetContextNodeIDs: [Fixtures.sampleNodeModRuntime],
                allowedRelativePaths: ["Sources"], resetContext: true, parentContext: parentContext
            )
        )
        #expect(explorerResult.isError == false)
        #expect(explorerResult.content.contains("Explorer found SampleFile version 1."))
        #expect(explorerResult.content.contains(Fixtures.footprintOpeningTag))
        #expect(explorerResult.content.contains("Sources/SampleFile.swift (read)"))

        let explorerID = AgentInstanceID(roleSlug: Fixtures.explorerSlug, ordinal: 1)
        #expect(harness.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: explorerID) == .standby)
        #expect(streamEventsCount.value == 2)
    }

    private func makeExplorerOrchestrationService(
        harness: SubagentTestEnvironment,
        streamEventsCount: MutexBox<Int>
    ) throws -> SubagentOrchestrationService {
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .execution,
            isDefault: true
        )
        try harness.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        enqueueExplorerDiscoveryScript(into: harness.llmClient)

        let bridge = SubagentRuntimeUIBridge(
            readSessionSnapshot: { targetAgent in
                let manifest = AgentManifestDescriptor.defaultManifest(
                    for: targetAgent,
                    using: DefaultSystemHarnessProvider.shared,
                    updatedAt: Date()
                )
                return SubagentRuntimeSessionSnapshot(
                    manifest: manifest,
                    executionChain: [model],
                    projectName: "TestProject"
                )
            },
            onStreamingStarted: { _ in streamEventsCount.withLock { $0 += 1 } },
            onStreamingFinished: { _, _, _, _ in streamEventsCount.withLock { $0 += 1 } }
        )

        return SubagentOrchestrationService(
            kernel: harness.kernel,
            keychainStore: harness.keychain,
            llmClient: harness.llmClient,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: harness.cancellationRegistry,
            workingContextTracker: harness.tracker,
            uiBridge: bridge
        )
    }

    private func enqueueExplorerDiscoveryScript(into llmClient: ScriptedTestLLMClient) {
        llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: Fixtures.callIDOne,
                toolName: AgentToolTokens.readFileToolName,
                argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 80, outputTokens: 20))
        ])
        llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "adv-exp-1",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"handoff","reason":"Scan complete"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 95, outputTokens: 15))
        ])
        llmClient.enqueueEvents([
            .textDelta("Explorer found SampleFile version 1."),
            .toolCall(AgentToolCall(
                id: "hof-exp-1",
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsJSON: #"{"status":"completed","headline":"Explorer found SampleFile version 1.","summary":"Explorer found SampleFile version 1.","exact_anchors":[{"path":"Sources/SampleFile.swift","start_line":1,"end_line":1}]}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 110, outputTokens: 25))
        ])
    }
}

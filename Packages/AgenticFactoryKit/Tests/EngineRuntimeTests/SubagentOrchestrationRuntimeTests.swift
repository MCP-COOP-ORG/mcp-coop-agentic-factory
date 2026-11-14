// ABOUTME: EngineRuntimeTests/SubagentOrchestrationRuntimeTests.swift
// ROLE: Юнит-тесты отряда резидентных саб-агентов: реестра отмен, форматтера памяти, трекера контекста и SubagentOrchestrationService.
// BOUNDARIES: Без сетевых запросов и без GUI; использует временные директории на диске и потокобезопасные in-memory моки.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.7b)

import CommonFoundation
import Domain
import EngineContext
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
        static let mainAgentCode = "MA"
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

    @Test("NonisolatedStepIndexCounter выдаёт строго монотонные индексы при конкурентном доступе")
    func stepIndexCounterMonotonicConcurrency() async {
        let counter = NonisolatedStepIndexCounter()
        let values = await withTaskGroup(of: Int.self, returning: [Int].self) { group in
            for _ in 0..<24 {
                group.addTask { counter.next() }
            }
            var collected: [Int] = []
            for await item in group {
                collected.append(item)
            }
            return collected.sorted()
        }
        #expect(values == Array(1...24))
    }

    @Test("AgentTurnCancellationRegistry поддерживает гранулярный Stop саб-агента и каскадный Stop от [MA]")
    func cancellationRegistryGranularAndCascadingStop() async {
        let registry = AgentTurnCancellationRegistry()
        let sessionID = UUID()
        let sa1 = AgentActorTag.subAgent(index: 1)
        let sa2 = AgentActorTag.subAgent(index: 2)

        let startedGate = MutexBox<Set<AgentActorTag>>([])
        async let sa1Outcome = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: sa1,
            operation: {
                _ = startedGate.withLock { $0.insert(sa1) }
                try? await Task.sleep(for: .seconds(5))
                return "sa1-completed"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        async let sa2Outcome = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: sa2,
            operation: {
                _ = startedGate.withLock { $0.insert(sa2) }
                try? await Task.sleep(for: .milliseconds(120))
                return "sa2-completed"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        while startedGate.read({ $0.count < 2 }) {
            await Task.yield()
        }

        // Гранулярная остановка SA-1 не затрагивает параллельно работающего SA-2.
        registry.cancelAgent(sessionID: sessionID, actorTag: sa1)

        let first = await sa1Outcome
        let second = await sa2Outcome
        #expect(first.wasCancelled == true)
        #expect(first.value == Fixtures.cancelledFallback)
        #expect(second.wasCancelled == false)
        #expect(second.value == "sa2-completed")

        // Каскадная остановка [MA] гасит всех активных агентов сессии.
        let cascadeStarted = MutexBox<Set<AgentActorTag>>([])
        async let maCascade = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: .mainAgent,
            operation: {
                _ = cascadeStarted.withLock { $0.insert(.mainAgent) }
                try? await Task.sleep(for: .seconds(5))
                return "ma-ok"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )
        async let saCascade = registry.runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: sa1,
            operation: {
                _ = cascadeStarted.withLock { $0.insert(sa1) }
                try? await Task.sleep(for: .seconds(5))
                return "sa-ok"
            },
            onCancelledFallback: { Fixtures.cancelledFallback }
        )

        while cascadeStarted.read({ $0.count < 2 }) {
            await Task.yield()
        }
        registry.cancelAgent(sessionID: sessionID, actorTag: .mainAgent)

        let maRes = await maCascade
        let saRes = await saCascade
        #expect(maRes.wasCancelled == true)
        #expect(saRes.wasCancelled == true)
        #expect(registry.activeAgents(in: sessionID).isEmpty)
    }

    @Test("SubagentMemoryFootprintFormatter рендерит дедуплицированный <subagent_memory_footprint>")
    func memoryFootprintFormatterRendersDeterministicBlock() {
        let snapshot = SubagentWorkingContextSnapshot(
            activeBrief: Fixtures.sampleObjective,
            recommendedNodeIDs: [Fixtures.sampleNodeModRuntime],
            queriedNodeIDs: [Fixtures.sampleNodeModRuntime, Fixtures.sampleNodeModSandbox],
            touchedFiles: [
                SubagentTouchedFileEntry(relativePath: "Sources/A.swift", wasModified: false, estimatedTokens: 40),
                SubagentTouchedFileEntry(relativePath: "Sources/B.swift", wasModified: true, estimatedTokens: 80)
            ],
            estimatedWindowTokens: 1_240
        )

        let roleSpec = DefaultSystemHarnessProvider.shared.roleSpec(for: .subAgent(index: 1))
        let warmBlock = SubagentMemoryFootprintFormatter.format(
            roleSpec: roleSpec,
            state: .standby,
            snapshot: snapshot,
            isKVCacheWarm: true
        )
        #expect(warmBlock.contains(Fixtures.footprintOpeningTag))
        #expect(warmBlock.contains("[SA-1]"))
        #expect(warmBlock.contains("standby"))
        #expect(warmBlock.contains("\(Fixtures.sampleNodeModRuntime), \(Fixtures.sampleNodeModSandbox)"))
        #expect(warmBlock.contains("Sources/A.swift (read), Sources/B.swift (modified)"))

        let combined = SubagentMemoryFootprintFormatter.appendFootprint(warmBlock, to: "Summary report")
        #expect(combined.hasPrefix("Summary report\n\n\(Fixtures.footprintOpeningTag)"))
    }

    @Test("SubagentWorkingContextTracker отслеживает чтение/запись, сброс в Sleep и реконструкцию из JSONL")
    func workingContextTrackerLifecycleAndReconstruction() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent(Fixtures.sampleFilePath)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Fixtures.sampleFileContent.utf8).write(to: fileURL)

        let sessionID = UUID()
        let sa1 = AgentActorTag.subAgent(index: 1)
        let tracker = SubagentWorkingContextTracker()

        let request = SubagentDelegationRequest(
            targetAgent: sa1,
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
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: sa1) == SubagentLifecycleState.working)

        let readCall = AgentToolCall(
            id: Fixtures.callIDOne,
            toolName: AgentToolTokens.readFileToolName,
            argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
        )
        tracker.recordToolCallCompleted(
            sessionID: sessionID,
            actorTag: sa1,
            call: readCall,
            result: AgentToolResult(
                toolCallID: Fixtures.callIDOne,
                toolName: AgentToolTokens.readFileToolName,
                content: Fixtures.sampleFileContent
            ),
            workspaceRootURL: tempDir,
            contextGraph: .empty
        )
        let editCall = AgentToolCall(
            id: Fixtures.callIDTwo,
            toolName: AgentToolTokens.editFileToolName,
            argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
        )
        tracker.recordToolCallCompleted(
            sessionID: sessionID,
            actorTag: sa1,
            call: editCall,
            result: AgentToolResult(
                toolCallID: Fixtures.callIDTwo,
                toolName: AgentToolTokens.editFileToolName,
                content: "Edited",
                modifiedRelativePaths: [Fixtures.sampleFilePath]
            ),
            workspaceRootURL: tempDir,
            contextGraph: .empty
        )

        let workingSnap = tracker.workingContextSnapshot(sessionID: sessionID, actorTag: sa1)
        #expect(workingSnap.touchedFiles.count == 1)
        #expect(workingSnap.touchedFiles.first?.wasModified == true)
        #expect(tracker.scopedNodeIDs(sessionID: sessionID, actorTag: sa1) == [Fixtures.sampleNodeModRuntime])

        tracker.recordStepWindowTokens(sessionID: sessionID, actorTag: sa1, totalWindowTokens: 320)
        let finishedSnap = tracker.recordDelegationFinished(
            sessionID: sessionID,
            actorTag: sa1,
            finalState: .standby
        )
        #expect(finishedSnap.estimatedWindowTokens == 320)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: sa1) == SubagentLifecycleState.standby)

        tracker.resetSubagentToSleep(sessionID: sessionID, actorTag: sa1)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: sa1) == SubagentLifecycleState.sleeping)
        #expect(tracker.workingContextSnapshot(sessionID: sessionID, actorTag: sa1).isEmpty)

        // Проверка реконструкции из JSONL-последовательности с отсечкой по resetMemory: true.
        let events: [AgentSessionEvent] = [
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: sa1,
                payload: .userPromptSubmitted(promptPreview: "Old task\n[Scoped .context/ Nodes]: old-node", blobReference: nil)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: sa1,
                payload: .subagentStateChanged(state: .sleeping, resetMemory: true)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: sa1,
                payload: .subagentSpawned(contextSlice: SubagentContextSlice(
                    parentSessionID: sessionID,
                    parentEventID: UUID(),
                    targetSubagentTag: sa1,
                    taskGoal: Fixtures.sampleObjective,
                    targetContextNodeIDs: [Fixtures.sampleNodeModSandbox]
                ))
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: sa1,
                payload: .userPromptSubmitted(
                    promptPreview: "\(Fixtures.sampleObjective)\n[Scoped .context/ Nodes]: \(Fixtures.sampleNodeModSandbox)",
                    blobReference: nil
                )
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: sa1,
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
                actorTag: sa1,
                payload: .subagentStateChanged(state: .standby, resetMemory: false)
            )
        ]

        tracker.reconstructSession(
            sessionID: sessionID,
            declaredAgents: DefaultSystemHarnessProvider.shared.declaredSquadAgents,
            eventsByAgent: [sa1: events],
            telemetryByAgent: [:],
            activeExecutingAgents: [],
            workspaceRootURL: tempDir,
            contextGraph: .empty
        )
        let reconstructed = tracker.workingContextSnapshot(sessionID: sessionID, actorTag: sa1)
        #expect(tracker.lifecycleState(sessionID: sessionID, actorTag: sa1) == SubagentLifecycleState.standby)
        #expect(reconstructed.activeBrief == Fixtures.sampleObjective)
        #expect(reconstructed.recommendedNodeIDs == [Fixtures.sampleNodeModSandbox])
        #expect(reconstructed.touchedFiles.map { $0.relativePath } == [Fixtures.sampleFilePath])
    }

    @Test("SubagentOrchestrationService валидирует роли, снимает право записи у Explorer и возвращает Standby-отчёт")
    func subagentOrchestrationServiceExecutesReadOnlyExplorerAndRejectsInvalidTargets() async throws {
        let harness = try SubagentTestEnvironment.make()
        defer { harness.cleanup() }

        let authority = try await harness.kernel.bootstrapSession()
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .execution,
            isDefault: true
        )
        try harness.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)

        let sampleFileURL = authority.rootDirectoryURL.appendingPathComponent(Fixtures.sampleFilePath)
        try FileManager.default.createDirectory(at: sampleFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Fixtures.sampleFileContent.utf8).write(to: sampleFileURL)

        harness.llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: Fixtures.callIDOne,
                toolName: AgentToolTokens.readFileToolName,
                argumentsJSON: #"{"path":"Sources/SampleFile.swift"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 80, outputTokens: 20))
        ])
        harness.llmClient.enqueueEvents([
            .textDelta("Explorer found SampleFile version 1."),
            .usage(LLMTokenUsage(inputTokens: 110, outputTokens: 25))
        ])

        let streamEventsCount = MutexBox<Int>(0)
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

        let service = SubagentOrchestrationService(
            kernel: harness.kernel,
            keychainStore: harness.keychain,
            llmClient: harness.llmClient,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: harness.cancellationRegistry,
            workingContextTracker: harness.tracker,
            uiBridge: bridge
        )

        let parentContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority
        )

        // 1. Попытка делегировать в [MA] отклоняется с ошибкой.
        let rejectedMA = await service.executeDelegation(
            callID: Fixtures.callIDOne,
            rawAgentIdentifier: Fixtures.mainAgentCode,
            objective: Fixtures.sampleObjective,
            targetContextNodeIDs: [],
            allowedRelativePaths: [],
            resetContext: false,
            parentContext: parentContext
        )
        #expect(rejectedMA.isError == true)

        // 2. Попытка делегировать несуществующему слаговому идентификатору отклоняется с ошибкой.
        let rejectedUnknown = await service.executeDelegation(
            callID: Fixtures.callIDTwo,
            rawAgentIdentifier: Fixtures.unknownSlug,
            objective: Fixtures.sampleObjective,
            targetContextNodeIDs: [],
            allowedRelativePaths: [],
            resetContext: false,
            parentContext: parentContext
        )
        #expect(rejectedUnknown.isError == true)

        // 3. Делегирование в Explorer исполняет автономный Loop и переводит SA-1 в Standby с <subagent_memory_footprint>.
        let explorerResult = await service.executeDelegation(
            callID: Fixtures.callIDOne,
            rawAgentIdentifier: Fixtures.explorerSlug,
            objective: Fixtures.sampleObjective,
            targetContextNodeIDs: [Fixtures.sampleNodeModRuntime],
            allowedRelativePaths: ["Sources"],
            resetContext: true,
            parentContext: parentContext
        )
        #expect(explorerResult.isError == false)
        #expect(explorerResult.content.contains("Explorer found SampleFile version 1."))
        #expect(explorerResult.content.contains(Fixtures.footprintOpeningTag))
        #expect(explorerResult.content.contains("Sources/SampleFile.swift (read)"))

        let sa1 = AgentActorTag.subAgent(index: 1)
        #expect(harness.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: sa1) == SubagentLifecycleState.standby)
        #expect(streamEventsCount.value == 2)
    }
}

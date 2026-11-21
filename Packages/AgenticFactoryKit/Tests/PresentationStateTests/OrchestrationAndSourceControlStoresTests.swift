// ABOUTME: PresentationStateTests/OrchestrationAndSourceControlStoresTests.swift
// ROLE: Модульные тесты реактивных сторов OrchestrationStore и SourceControlStore на Struct Witness портах.
// BOUNDARIES: Запрещены реальный git, файловый ввод-вывод, сетевые вызовы и зависимость от Engine*.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("OrchestrationStore & SourceControlStore")
struct OrchestrationAndSourceControlStoresTests {
    private enum TestTokens {
        static let sessionID = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA")!
        static let primaryModelID = UUID(uuidString: "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBB1")!
        static let fallbackModelID = UUID(uuidString: "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBB2")!
        static let customMCPServerID = "custom-mcp"
        static let customMCPTitle = "Custom MCP"
        static let customMCPEnvKey = "CUSTOM_API_KEY"
        static let customMCPSecretValue = "secret-token-123"
        static let simulatedFailureText = "Simulated port failure"
        static let dirSources = "Sources/PresentationState"
        static let dirTests = "Tests/PresentationStateTests"
        static let fileAlpha = "AlphaStore.swift"
        static let fileBeta = "BetaStore.swift"
        static let fileTests = "AlphaStoreTests.swift"
        static let linePrefix = "let line"
        static let updatedHeader = "package let line0 = 1"
        static let updatedFooter = "package let line39 = 99"
        static let dryRunCommand = "swift build --target PresentationState"
        static let shadowRootPath = "/tmp/mcp-coop-shadow-test"
        static let shadowStdout = "Build complete!"
        static let branchMain = "main"
        static let branchIsolated = "mcp-coop/worktree-1"
    }

    private struct SimulatedPortError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    @Test("Привязка и удаление моделей в когнитивных слотах агентов")
    func assignAndRemoveModelSlots() async {
        var assignedCalls: [(AgentActorTag, AgentModelModuleKind, UUID)] = []
        var removedCalls: [(AgentActorTag, AgentModelModuleKind, UUID)] = []

        let port = OrchestrationActionPort(
            assignModelToSlot: { _, actor, slot, modelID in
                assignedCalls.append((actor, slot, modelID))
            },
            removeModelFromSlot: { _, actor, slot, modelID in
                removedCalls.append((actor, slot, modelID))
            }
        )

        let store = OrchestrationStore(activeSessionID: TestTokens.sessionID, port: port)

        await store.assignModelToSlot(modelID: TestTokens.primaryModelID, slot: .thinking)
        await store.assignModelToSlot(modelID: TestTokens.fallbackModelID, slot: .thinking)
        await store.assignModelToSlot(modelID: TestTokens.primaryModelID, slot: .thinking)
        await store.assignModelToSlot(
            modelID: TestTokens.primaryModelID,
            slot: .execution,
            for: .subAgent(index: 1)
        )

        #expect(store.modelChain(for: .mainAgent, slot: .thinking) == [
            TestTokens.primaryModelID,
            TestTokens.fallbackModelID
        ])
        #expect(store.modelChain(for: .subAgent(index: 1), slot: .execution) == [TestTokens.primaryModelID])
        #expect(assignedCalls.count == 4)

        await store.removeModelFromSlot(modelID: TestTokens.primaryModelID, slot: .thinking)
        #expect(store.modelChain(for: .mainAgent, slot: .thinking) == [TestTokens.fallbackModelID])

        await store.removeModelFromSlot(modelID: TestTokens.fallbackModelID, slot: .thinking)
        #expect(store.modelChain(for: .mainAgent, slot: .thinking).isEmpty)
        #expect(removedCalls.count == 2)
    }

    @Test("Переключение сущностей Harness синхронизирует манифест активного агента")
    func harnessEntityToggleSynchronizesAgentManifest() async {
        var toggledPairs: [(String, Bool)] = []
        let port = OrchestrationActionPort(
            setHarnessEntityEnabled: { _, _, entityID, isEnabled in
                toggledPairs.append((entityID, isEnabled))
            }
        )

        let store = OrchestrationStore(
            activeSessionID: TestTokens.sessionID,
            initialSnapshot: .previewSample,
            port: port
        )

        let ruleID = PresentationPreviewSeeds.sampleRuleEntityID
        #expect(store.isHarnessEntityEnabled(ruleID))
        #expect(store.activeAgentManifest?.boundRules.isEmpty == false)

        await store.toggleHarnessEntity(ruleID)
        #expect(!store.isHarnessEntityEnabled(ruleID))
        #expect(store.disabledHarnessIDs.contains(ruleID))
        #expect(store.activeAgentManifest?.boundRules.isEmpty == true)

        await store.toggleHarnessEntity(ruleID)
        #expect(store.isHarnessEntityEnabled(ruleID))
        #expect(store.activeAgentManifest?.boundRules.isEmpty == false)
        #expect(toggledPairs.count == 2)
    }

    @Test("Push-обновления MCP, субагентов, телеметрии и обработка ошибок порта")
    func mcpSubagentTelemetryAndErrorHandling() async {
        let customSnapshot = MCPServerSessionSnapshot(
            serverID: TestTokens.customMCPServerID,
            serverTitle: TestTokens.customMCPTitle,
            scope: .local,
            transport: .streamableHTTP(url: "https://mcp.example.com/sse"),
            requiredEnvKeys: [TestTokens.customMCPEnvKey],
            status: .connected(toolsCount: 3, resourcesCount: 1, promptsCount: 0)
        )

        let port = OrchestrationActionPort(
            refreshContextGraph: { _ in throw SimulatedPortError(message: TestTokens.simulatedFailureText) },
            syncMCPServers: { _ in [customSnapshot.serverID: customSnapshot] }
        )

        let store = OrchestrationStore(
            activeSessionID: TestTokens.sessionID,
            initialSnapshot: .previewSample,
            port: port
        )

        await store.syncMCPServers()
        #expect(store.mcpSnapshotsByServerID[TestTokens.customMCPServerID]?.status.isConnected == true)

        await store.saveMCPSecret(
            serverID: TestTokens.customMCPServerID,
            envKey: TestTokens.customMCPEnvKey,
            secretValue: TestTokens.customMCPSecretValue
        )
        #expect(
            store.configuredMCPSecretKeysByServerID[TestTokens.customMCPServerID]?.contains(
                TestTokens.customMCPEnvKey
            ) == true
        )

        await store.deleteMCPServer(serverID: TestTokens.customMCPServerID)
        #expect(store.mcpSnapshotsByServerID[TestTokens.customMCPServerID] == nil)

        let subagent = AgentActorTag.subAgent(index: 1)
        store.applySubagentLifecycle(.working, for: subagent)
        #expect(store.lifecycleState(for: subagent) == .working)

        store.applySubagentLifecycle(.sleeping, for: subagent, resetMemory: true)
        #expect(store.subagentWorkingContexts[subagent] == nil)

        let freshContext = SubagentWorkingContextSnapshot(
            activeBrief: TestTokens.customMCPTitle,
            estimatedWindowTokens: 512
        )
        store.applySubagentContext(freshContext, for: subagent)
        #expect(store.subagentWorkingContexts[subagent] == freshContext)

        await store.setSubagentOverride(.stopped, for: subagent)
        #expect(store.lifecycleState(for: subagent) == .stopped)
        #expect(store.subagentWorkingContexts[subagent] == nil)

        let subagentTelemetry = AgentSessionTelemetrySnapshot.empty(
            sessionID: TestTokens.sessionID,
            agentActor: subagent
        )
        store.applyTelemetry(subagentTelemetry)
        store.selectAgent(subagent)
        #expect(store.selectedAgentTag == subagent)
        #expect(store.sessionTelemetry == subagentTelemetry)

        await store.refreshContextGraph()
        #expect(store.lastErrorMessage == TestTokens.simulatedFailureText)
        store.dismissError()
        #expect(store.lastErrorMessage == nil)
    }

    @Test("Построение дерева директорий Git, фильтрация и runtime-upsert файлов")
    func sourceControlDirectoryTreeAndRuntimeUpsert() async {
        let initialAlpha = AgentChangedFileItem(
            directoryPath: TestTokens.dirSources,
            fileName: TestTokens.fileAlpha,
            kind: .added,
            addedLines: 20,
            deletedLines: 0
        )
        let initialTests = AgentChangedFileItem(
            directoryPath: TestTokens.dirTests,
            fileName: TestTokens.fileTests,
            kind: .modified,
            addedLines: 12,
            deletedLines: 4
        )

        let port = SourceControlActionPort(
            scanChanges: { _ in
                SourceControlSnapshot(
                    changedFiles: [initialAlpha, initialTests],
                    branchName: TestTokens.branchMain,
                    isolationMode: .directCheckout,
                    isGitRepository: true
                )
            }
        )

        let store = SourceControlStore(port: port)
        await store.scanChanges(sessionID: TestTokens.sessionID)

        #expect(store.isGitRepository)
        #expect(store.branchName == TestTokens.branchMain)
        #expect(store.changedFiles.count == 2)
        #expect(store.totalAddedLines == 32)
        #expect(store.totalDeletedLines == 4)
        #expect(!store.directoryTree.isEmpty)

        let updatedAlpha = AgentChangedFileItem(
            directoryPath: TestTokens.dirSources,
            fileName: TestTokens.fileAlpha,
            kind: .modified,
            addedLines: 35,
            deletedLines: 2
        )
        let addedBeta = AgentChangedFileItem(
            directoryPath: TestTokens.dirSources,
            fileName: TestTokens.fileBeta,
            kind: .deleted,
            addedLines: 0,
            deletedLines: 18
        )
        store.upsertChangedFile(updatedAlpha)
        store.upsertChangedFile(addedBeta)

        #expect(store.changedFiles.count == 3)
        #expect(store.totalAddedLines == 47)
        #expect(store.totalDeletedLines == 24)

        store.selectedChangeKindFilter = .deleted
        #expect(store.filteredChangedFiles.count == 1)
        #expect(store.directoryTree.reduce(0) { $0 + $1.totalFileCount } == 1)

        store.selectedChangeKindFilter = nil
        store.sortOrder = .mostChanged
        #expect(store.filteredChangedFiles.first?.fileName == TestTokens.fileAlpha)
        #expect(store.directoryTree.first?.files.first?.fileName == TestTokens.fileAlpha)
        store.sortOrder = .path
    }

    @Test("Раскрытие свёрнутых диапазонов диффа, откат правок, переключение изоляции и Shadow dry-run")
    func diffExpansionRevertIsolationAndShadowDryRun() async throws {
        let targetFile = AgentChangedFileItem(
            directoryPath: TestTokens.dirSources,
            fileName: TestTokens.fileAlpha,
            kind: .modified,
            addedLines: 2,
            deletedLines: 2
        )

        let oldLines = (0..<40).map { "\(TestTokens.linePrefix)\($0) = \($0)" }
        var newLines = oldLines
        newLines[0] = TestTokens.updatedHeader
        newLines[39] = TestTokens.updatedFooter

        let richDiff = AgentFileDiffDocument.build(
            for: targetFile,
            oldLines: oldLines,
            newLines: newLines
        )

        let dryRunOutcome = ShadowDryRunOutcome(
            executionResult: SandboxExecutionResult(
                exitCode: 0,
                stdout: Data(TestTokens.shadowStdout.utf8),
                durationMilliseconds: 85
            ),
            delta: ShadowExecutionDelta(
                sessionID: TestTokens.sessionID,
                commandLine: TestTokens.dryRunCommand,
                executedTier: .seatbeltProcess,
                shadowRootPath: TestTokens.shadowRootPath,
                modifiedRelativePaths: [targetFile.relativePath]
            )
        )

        var discardedDeltaIDs: [UUID] = []
        var appliedDeltaIDs: [UUID] = []

        let port = SourceControlActionPort(
            loadFileDiff: { _, _ in richDiff },
            revertFile: { _, _ in SourceControlSnapshot(changedFiles: [], isGitRepository: true) },
            switchIsolationMode: { _, mode in
                SourceControlSnapshot(
                    changedFiles: [targetFile],
                    branchName: TestTokens.branchIsolated,
                    isolationMode: mode,
                    isGitRepository: true
                )
            },
            pushCurrentBranch: { _ in
                SourceControlSnapshot(
                    changedFiles: [targetFile],
                    unpushedCommits: [],
                    branchName: TestTokens.branchIsolated,
                    isolationMode: .isolatedSnapshot,
                    isGitRepository: true
                )
            },
            runShadowDryRun: { _, _ in dryRunOutcome },
            applyShadowDryRun: { _, deltaID in
                appliedDeltaIDs.append(deltaID)
                return SourceControlSnapshot(
                    changedFiles: [targetFile],
                    branchName: TestTokens.branchIsolated,
                    isolationMode: .isolatedSnapshot,
                    isGitRepository: true
                )
            },
            discardShadowDryRun: { _, deltaID in
                discardedDeltaIDs.append(deltaID)
            }
        )

        let store = SourceControlStore(
            activeSessionID: TestTokens.sessionID,
            initialSnapshot: SourceControlSnapshot(
                changedFiles: [targetFile],
                unpushedCommits: PresentationPreviewSeeds.sampleUnpushedCommits,
                branchName: TestTokens.branchMain,
                isolationMode: .directCheckout,
                isGitRepository: true
            ),
            port: port
        )

        await store.loadFileDiff(for: targetFile)
        let loadedDiff = try #require(store.activeDiffDocument)

        let collapsedSegmentID = try #require(
            loadedDiff.segments.compactMap { segment -> UUID? in
                if case .collapsed(let range) = segment {
                    return range.id
                }
                return nil
            }.first
        )

        let initialHunkLinesCount = loadedDiff.segments.reduce(0) { $0 + $1.lines.count }
        store.expandCollapsedDiffRange(id: collapsedSegmentID)
        let expandedDiff = try #require(store.activeDiffDocument)
        let expandedHunkLinesCount = expandedDiff.segments.reduce(0) { $0 + $1.lines.count }
        #expect(expandedHunkLinesCount > initialHunkLinesCount)

        await store.switchIsolationMode(.isolatedSnapshot)
        #expect(store.isolationMode == WorkspaceIsolationMode.isolatedSnapshot)
        #expect(store.branchName == TestTokens.branchIsolated)

        await store.pushCurrentBranch()
        #expect(store.unpushedCommits.isEmpty)

        await store.runShadowDryRun(commandLine: TestTokens.dryRunCommand)
        #expect(store.shadowDryRunOutcome == dryRunOutcome)

        await store.discardShadowDryRun()
        #expect(store.shadowDryRunOutcome == nil)
        #expect(discardedDeltaIDs == [dryRunOutcome.delta.id])

        await store.runShadowDryRun(commandLine: TestTokens.dryRunCommand)
        await store.applyShadowDryRun()
        #expect(store.shadowDryRunOutcome == nil)
        #expect(appliedDeltaIDs == [dryRunOutcome.delta.id])

        await store.revertFile(targetFile)
        #expect(store.changedFiles.isEmpty)
        #expect(store.activeDiffDocument == nil)
    }

    @Test("OrchestrationStore детерминированно сортирует MCP-снимки и теги агентов телеметрии")
    func orchestrationStoreSortedProjections() {
        let store = OrchestrationStore.previewMock()
        let zeta = MCPServerSessionSnapshot(
            serverID: "zeta",
            serverTitle: "zeta-server",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0)
        )
        let alpha = MCPServerSessionSnapshot(
            serverID: "alpha",
            serverTitle: "Alpha-Server",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0)
        )
        store.applyMCPSnapshot(zeta)
        store.applyMCPSnapshot(alpha)
        let sortedIDs = store.sortedMCPSnapshots.map(\.serverID)
        if let alphaIndex = sortedIDs.firstIndex(of: "alpha"),
           let zetaIndex = sortedIDs.firstIndex(of: "zeta") {
            #expect(alphaIndex < zetaIndex)
        }

        let sa2 = AgentSessionTelemetrySnapshot(sessionID: TestTokens.sessionID, agentActor: .subAgent(index: 2))
        let ma = AgentSessionTelemetrySnapshot(sessionID: TestTokens.sessionID, agentActor: .mainAgent)
        store.applyTelemetry(sa2)
        store.applyTelemetry(ma)
        let sortedCodes = store.sortedTelemetryAgents.map(\.code)
        if let maIndex = sortedCodes.firstIndex(of: AgentActorTag.mainAgent.code),
           let sa2Index = sortedCodes.firstIndex(of: AgentActorTag.subAgent(index: 2).code) {
            #expect(maIndex < sa2Index)
        }
    }

    @Test("SourceControlStore switchBranch updates branchName via port")
    func sourceControlSwitchBranch() async {
        let store = SourceControlStore.previewMock()
        #expect(store.availableBranches.first == PresentationPreviewSeeds.sampleBranchName)

        await store.switchBranch("feature/header-breadcrumbs")
        #expect(store.branchName == "feature/header-breadcrumbs")
        #expect(store.lastErrorMessage == nil)
    }

    @Test("SourceControlStore handles switchBranch failure and isolation toggle via mock port")
    @MainActor
    func sourceControlSwitchBranchFailureAndIsolation() async {
        enum MockError: Error { case checkoutBlocked }
        let sessionID = UUID()
        let mockPort = SourceControlActionPort(
            scanChanges: { _ in
                SourceControlSnapshot(
                    branchName: "main",
                    availableBranches: ["main", "develop"],
                    isolationMode: .directCheckout,
                    isGitRepository: true
                )
            },
            switchIsolationMode: { _, mode in
                SourceControlSnapshot(
                    branchName: "main",
                    availableBranches: ["main", "develop"],
                    isolationMode: mode,
                    isGitRepository: true
                )
            },
            switchBranch: { _, _ in
                throw MockError.checkoutBlocked
            }
        )
        let store = SourceControlStore(activeSessionID: sessionID, port: mockPort)
        await store.scanChanges()
        #expect(store.availableBranches == ["main", "develop"])

        await store.switchIsolationMode(.isolatedSnapshot)
        #expect(store.isolationMode == .isolatedSnapshot)

        await store.switchBranch("develop")
        #expect(store.branchName == "main")
        #expect(store.lastErrorMessage != nil)
    }

    @Test("SourceControlStore.commitChanges ignores blank message and applies updated snapshot")
    @MainActor
    func sourceControlCommitChangesFlow() async {
        var committedMessages: [String] = []
        let mockPort = SourceControlActionPort(
            commitChanges: { _, message in
                committedMessages.append(message)
                return SourceControlSnapshot(branchName: "main", isGitRepository: true)
            }
        )
        let store = SourceControlStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample,
            port: mockPort
        )
        await store.commitChanges(message: "   ")
        #expect(committedMessages.isEmpty)
        #expect(!store.changedFiles.isEmpty)

        await store.commitChanges(message: "  feat: polish changes panel  ")
        #expect(committedMessages == ["feat: polish changes panel"])
        #expect(store.changedFiles.isEmpty)
        #expect(store.lastErrorMessage == nil)
    }
}

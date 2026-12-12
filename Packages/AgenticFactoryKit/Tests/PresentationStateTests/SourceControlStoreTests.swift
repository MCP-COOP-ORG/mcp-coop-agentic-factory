// ABOUTME: PresentationStateTests/SourceControlStoreTests.swift
// ROLE: Модульные тесты реактивного стора SourceControlStore: дерево изменений, диффы, изоляция и Shadow dry-run.
// BOUNDARIES: Запрещены реальный git, файловый ввод-вывод, сетевые вызовы и зависимость от Engine*.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@MainActor
@Suite("SourceControlStore")
struct SourceControlStoreTests {
    private enum TestTokens {
        static let sessionID = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA") ?? UUID()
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

    @Test
    func `Построение дерева директорий Git, фильтрация и runtime-upsert файлов`() async {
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

        upsertAndVerifyFilters(in: store)
    }

    @Test
    func `Раскрытие свёрнутых диапазонов диффа, откат правок, переключение изоляции и Shadow dry-run`() async throws {
        let targetFile = AgentChangedFileItem(
            directoryPath: TestTokens.dirSources,
            fileName: TestTokens.fileAlpha,
            kind: .modified,
            addedLines: 2,
            deletedLines: 2
        )
        let dryRunOutcome = makeDryRunOutcome(for: targetFile)
        var discardedDeltaIDs: [UUID] = []
        var appliedDeltaIDs: [UUID] = []

        let store = makeDiffAndDryRunStore(
            targetFile: targetFile,
            dryRunOutcome: dryRunOutcome,
            onApply: { appliedDeltaIDs.append($0) },
            onDiscard: { discardedDeltaIDs.append($0) }
        )

        await store.loadFileDiff(for: targetFile)
        let loadedDiff = try #require(store.activeDiffDocument)
        let collapsedSegmentID = try #require(firstCollapsedSegmentID(in: loadedDiff))

        let initialHunkLinesCount = loadedDiff.segments.reduce(0) { $0 + $1.lines.count }
        store.expandCollapsedDiffRange(id: collapsedSegmentID)
        let expandedDiff = try #require(store.activeDiffDocument)
        #expect(expandedDiff.segments.reduce(0) { $0 + $1.lines.count } > initialHunkLinesCount)

        await store.switchIsolationMode(.isolatedSnapshot)
        #expect(store.isolationMode == WorkspaceIsolationMode.isolatedSnapshot)
        #expect(store.branchName == TestTokens.branchIsolated)

        await store.pushCurrentBranch()
        #expect(store.unpushedCommits.isEmpty)

        await store.runShadowDryRun(commandLine: TestTokens.dryRunCommand)
        #expect(store.shadowDryRunOutcome == dryRunOutcome)
        await store.discardShadowDryRun()
        #expect(store.shadowDryRunOutcome == nil && discardedDeltaIDs == [dryRunOutcome.delta.id])

        await store.runShadowDryRun(commandLine: TestTokens.dryRunCommand)
        await store.applyShadowDryRun()
        #expect(store.shadowDryRunOutcome == nil && appliedDeltaIDs == [dryRunOutcome.delta.id])

        await store.revertFile(targetFile)
        #expect(store.changedFiles.isEmpty && store.activeDiffDocument == nil)
    }

    private func upsertAndVerifyFilters(in store: SourceControlStore) {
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

        store.setChangeKindFilter(.deleted)
        #expect(store.filteredChangedFiles.count == 1)
        #expect(store.directoryTree.reduce(0) { $0 + $1.totalFileCount } == 1)

        store.setChangeKindFilter(nil)
        store.setSortOrder(.mostChanged)
        #expect(store.filteredChangedFiles.first?.fileName == TestTokens.fileAlpha)
        #expect(store.directoryTree.first?.files.first?.fileName == TestTokens.fileAlpha)
        store.setSortOrder(.path)
    }

    private func makeDiffAndDryRunStore(
        targetFile: AgentChangedFileItem,
        dryRunOutcome: ShadowDryRunOutcome,
        onApply: @escaping @MainActor (UUID) -> Void,
        onDiscard: @escaping @MainActor (UUID) -> Void
    ) -> SourceControlStore {
        let port = makeDiffAndDryRunPort(
            targetFile: targetFile,
            richDiff: makeRichDiff(for: targetFile),
            dryRunOutcome: dryRunOutcome,
            onApply: onApply,
            onDiscard: onDiscard
        )
        return SourceControlStore(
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
    }

    private func firstCollapsedSegmentID(in document: AgentFileDiffDocument) -> UUID? {
        document.segments.compactMap { segment -> UUID? in
            if case let .collapsed(range) = segment {
                return range.id
            }
            return nil
        }.first
    }

    private func makeRichDiff(for targetFile: AgentChangedFileItem) -> AgentFileDiffDocument {
        let oldLines = (0 ..< 40).map { "\(TestTokens.linePrefix)\($0) = \($0)" }
        var newLines = oldLines
        newLines[0] = TestTokens.updatedHeader
        newLines[39] = TestTokens.updatedFooter
        return AgentFileDiffDocument.build(for: targetFile, oldLines: oldLines, newLines: newLines)
    }

    private func makeDryRunOutcome(for targetFile: AgentChangedFileItem) -> ShadowDryRunOutcome {
        ShadowDryRunOutcome(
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
    }

    private func makeDiffAndDryRunPort(
        targetFile: AgentChangedFileItem,
        richDiff: AgentFileDiffDocument,
        dryRunOutcome: ShadowDryRunOutcome,
        onApply: @escaping @MainActor (UUID) -> Void,
        onDiscard: @escaping @MainActor (UUID) -> Void
    ) -> SourceControlActionPort {
        SourceControlActionPort(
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
                onApply(deltaID)
                return SourceControlSnapshot(
                    changedFiles: [targetFile],
                    branchName: TestTokens.branchIsolated,
                    isolationMode: .isolatedSnapshot,
                    isGitRepository: true
                )
            },
            discardShadowDryRun: { _, deltaID in
                onDiscard(deltaID)
            }
        )
    }

    @Test
    func `requestOpenCommitPopover sets pending flag, resets blocking filter, and consumes once`() {
        let emptyStore = SourceControlStore()
        emptyStore.requestOpenCommitPopover()
        #expect(emptyStore.hasPendingCommitPopoverRequest)
        #expect(!emptyStore.consumePendingCommitPopoverRequest())
        #expect(!emptyStore.hasPendingCommitPopoverRequest)

        let modifiedFile = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "App.swift",
            kind: .modified,
            addedLines: 4,
            deletedLines: 1
        )
        let store = SourceControlStore(
            initialSnapshot: SourceControlSnapshot(changedFiles: [modifiedFile], isGitRepository: true)
        )
        store.setChangeKindFilter(.deleted)
        #expect(store.filteredChangedFiles.isEmpty)

        store.requestOpenCommitPopover()
        #expect(store.commitPopoverNonce == 1)
        #expect(store.hasPendingCommitPopoverRequest)
        #expect(store.selectedChangeKindFilter == nil)
        #expect(store.filteredChangedFiles.count == 1)

        #expect(store.consumePendingCommitPopoverRequest())
        #expect(!store.hasPendingCommitPopoverRequest)
        #expect(!store.consumePendingCommitPopoverRequest())
    }
}

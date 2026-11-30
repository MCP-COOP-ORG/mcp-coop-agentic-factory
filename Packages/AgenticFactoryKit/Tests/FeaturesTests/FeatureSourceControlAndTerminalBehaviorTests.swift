// ABOUTME: FeaturesTests/FeatureSourceControlAndTerminalBehaviorTests.swift
// ROLE: Поведенческие тесты расчёта ширины диффов, кэша ханков, фильтрации SourceControl и LRU-жизненного цикла TerminalSessionPool.
// BOUNDARIES: Использует @testable import FeatureSourceControl и FeatureTerminal без запуска реального PTY или git.
// CONTEXT: Закрывает поведенческие инварианты FeatureSourceControl и FeatureTerminal в FeaturesTests.

import AppKit
import DesignSystem
import Domain
@testable import FeatureSourceControl
@testable import FeatureTerminal
import Foundation
import PresentationState
import Testing

@Suite("FeatureSourceControl & FeatureTerminal Behavioral Tests")
@MainActor
struct FeatureSourceControlAndTerminalBehaviorTests {
    @Test
    func `DiffTextThemeAdapter weights tabs and non-ASCII characters accurately and caches hunk widths`() {
        #expect(DiffTextThemeAdapter.weightedLength(of: "abcd") == 4)
        #expect(DiffTextThemeAdapter.weightedLength(of: "\t") == 4)
        #expect(DiffTextThemeAdapter.weightedLength(of: "Привет") == 12)
        #expect(DiffTextThemeAdapter.weightedLength(of: "日本語") == 6)

        let shortLine = AgentDiffLine(kind: .context, oldLineNumber: 1, newLineNumber: 1, text: "let a = 1")
        let tabbedLine = AgentDiffLine(
            kind: .added,
            oldLineNumber: 2,
            newLineNumber: 2,
            text: "\t\t\tlet wideValue = \"Привет мир — long line\""
        )
        let narrowWidth = DiffTextThemeAdapter.maxLineWidth(for: [shortLine])
        let wideWidth = DiffTextThemeAdapter.maxLineWidth(for: [shortLine, tabbedLine])
        #expect(wideWidth > narrowWidth)

        let cache = DiffHunkWidthCache()
        let hunkID = UUID()
        let firstMeasured = cache.maxLineWidth(for: hunkID, lines: [shortLine, tabbedLine])
        let secondMeasured = cache.maxLineWidth(for: hunkID, lines: [shortLine, tabbedLine])
        #expect(firstMeasured == secondMeasured)
        #expect(firstMeasured == wideWidth)
    }

    @Test
    func `STUnifiedDiffTextViewBridge and SourceControlStore filter, sort, and render multi-hunk diffs cleanly`() {
        let fileA = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "Zeta.swift",
            kind: .modified,
            addedLines: 4,
            deletedLines: 1
        )
        let fileB = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "Alpha.swift",
            kind: .added,
            addedLines: 25,
            deletedLines: 0
        )
        let snapshot = SourceControlSnapshot(
            changedFiles: [fileA, fileB],
            branchName: "main",
            availableBranches: ["main", "develop"],
            isGitRepository: true
        )
        let store = SourceControlStore(activeSessionID: UUID(), initialSnapshot: snapshot)

        #expect(store.filteredChangedFiles.map(\.relativePath) == ["Sources/Alpha.swift", "Sources/Zeta.swift"])
        store.setChangeKindFilter(.modified)
        #expect(store.filteredChangedFiles.map(\.relativePath) == ["Sources/Zeta.swift"])
        store.setChangeKindFilter(nil)
        store.setSortOrder(.mostChanged)
        #expect(store.filteredChangedFiles.first?.relativePath == "Sources/Alpha.swift")

        let lines = [
            AgentDiffLine(kind: .context, oldLineNumber: 10, newLineNumber: 10, text: "func run() {"),
            AgentDiffLine(kind: .deleted, oldLineNumber: 11, newLineNumber: nil, text: "    oldCall()"),
            AgentDiffLine(kind: .added, oldLineNumber: nil, newLineNumber: 11, text: "    newCall() // кириллица")
        ]
        let collapsed = AgentDiffCollapsedRange(
            startOldLine: 12,
            endOldLine: 19,
            startNewLine: 12,
            endNewLine: 19
        )
        let doc = AgentFileDiffDocument(
            fileItem: fileA,
            segments: [.hunk(id: UUID(), lines: lines), .collapsed(collapsed)]
        )
        let bridge = STUnifiedDiffTextViewBridge(
            document: doc,
            languageManager: .shared,
            onExpandRange: { _ in }
        )
        renderFeatureViewInHost(bridge, state: WorkbenchStateContainer.previewMock(), palette: .light)
        renderFeatureViewInHost(bridge, state: WorkbenchStateContainer.previewMock(), palette: .warmGraphite)
    }

    @Test
    func `TerminalSessionPool protects focused and recently accessed sessions from LRU eviction`() {
        let pool = TerminalSessionPool(autoStartProcesses: false, maxLiveSessions: 2)
        let sessionA = UUID()
        let sessionB = UUID()
        let sessionC = UUID()

        let controllerA = pool.controller(for: sessionA, workingDirectoryPath: "/tmp")
        controllerA.isFocused = true
        _ = pool.controller(for: sessionB, workingDirectoryPath: "/tmp")
        _ = pool.controller(for: sessionC, workingDirectoryPath: "/tmp")

        #expect(pool.activeSessionIDs.contains(sessionA))
        #expect(!pool.activeSessionIDs.contains(sessionB))
        #expect(pool.activeSessionIDs.contains(sessionC))

        controllerA.synchronizeWorkingDirectory("/var/tmp")
        #expect(controllerA.workingDirectoryPath == URL(fileURLWithPath: "/var/tmp").standardizedFileURL.path)
        controllerA.synchronizeWorkingDirectory("   ")
        #expect(controllerA.workingDirectoryPath == URL(fileURLWithPath: "/var/tmp").standardizedFileURL.path)

        pool.evictAll()
        #expect(pool.activeSessionIDs.isEmpty)
        #expect(controllerA.isTerminatedIntentionally)
    }

    @Test
    func `TerminalHostNSView attaches controller and switches themes idempotently`() {
        let pool = TerminalSessionPool(autoStartProcesses: false, maxLiveSessions: 2)
        let sessionA = UUID()
        let sessionB = UUID()
        let controllerA = pool.controller(for: sessionA, workingDirectoryPath: "/tmp")
        let controllerB = pool.controller(for: sessionB, workingDirectoryPath: "/tmp")

        let hostView = TerminalHostNSView(frame: NSRect(x: 0, y: 0, width: 640, height: 320))
        hostView.attachIfNeeded(controller: controllerA, theme: .light)
        #expect(hostView.subviews.count == 1)
        #expect(controllerA.terminalView.accessibilityIdentifier() == AppAccessibilityIDs.Terminal.surface)

        hostView.attachIfNeeded(controller: controllerA, theme: .warmGraphite)
        #expect(hostView.subviews.count == 1)

        hostView.attachIfNeeded(controller: controllerB, theme: .warmGraphite)
        #expect(hostView.subviews.count == 1)
        #expect(hostView.subviews.first === controllerB.terminalView)
        pool.evictAll()
    }
}

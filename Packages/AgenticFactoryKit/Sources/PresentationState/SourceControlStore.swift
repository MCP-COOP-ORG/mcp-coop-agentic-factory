// ABOUTME: PresentationState/SourceControlStore.swift
// ROLE: Реактивный @Observable стор изменений рабочего дерева Git, мультифайловых диффов и Shadow dry-run.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и выполнение команд оболочки вне SourceControlActionPort.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation
import Observation

/// Порядок сортировки изменённых файлов в дереве контроля версий.
package enum SourceControlSortOrder: String, CaseIterable, Sendable, Equatable {
    case path
    case mostChanged
}

/// Реактивное хранилище Git-изменений, дерева директорий, открытого документа диффа и спекулятивного dry-run.
@Observable
package final class SourceControlStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var changedFiles: [AgentChangedFileItem]
    package var selectedChangeKindFilter: AgentChangeKind?
    package var sortOrder: SourceControlSortOrder = .path
    package private(set) var unpushedCommits: [AgentUnpushedCommitItem]
    package private(set) var branchName: String?
    package private(set) var availableBranches: [String]
    package private(set) var isolationMode: WorkspaceIsolationMode
    package private(set) var isGitRepository: Bool
    package private(set) var activeDiffDocument: AgentFileDiffDocument?
    package private(set) var shadowDryRunOutcome: ShadowDryRunOutcome?
    package private(set) var isBusy: Bool = false
    package private(set) var lastErrorMessage: String?

    @ObservationIgnored private let port: SourceControlActionPort
    @ObservationIgnored private let formatError: PresentationErrorFormatter

    package init(
        activeSessionID: UUID? = nil,
        initialSnapshot: SourceControlSnapshot = .empty,
        activeDiffDocument: AgentFileDiffDocument? = nil,
        shadowDryRunOutcome: ShadowDryRunOutcome? = nil,
        port: SourceControlActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.changedFiles = AgentChangedFileItem.sortDeterministically(initialSnapshot.changedFiles)
        self.unpushedCommits = initialSnapshot.unpushedCommits
        self.branchName = initialSnapshot.branchName
        self.availableBranches = initialSnapshot.availableBranches
        self.isolationMode = initialSnapshot.isolationMode
        self.isGitRepository = initialSnapshot.isGitRepository
        self.activeDiffDocument = activeDiffDocument
        self.shadowDryRunOutcome = shadowDryRunOutcome
        self.port = port
        self.formatError = formatError
    }

    // MARK: - Вычисляемые проекции дерева изменений

    package var filteredChangedFiles: [AgentChangedFileItem] {
        let filtered: [AgentChangedFileItem] = if let filter = selectedChangeKindFilter {
            changedFiles.filter { $0.kind == filter }
        } else {
            changedFiles
        }

        switch sortOrder {
        case .path:
            return filtered
        case .mostChanged:
            return filtered.sorted(by: Self.isMoreChanged)
        }
    }

    package var directoryTree: [AgentChangeDirectoryTreeNode] {
        let baseTree = AgentChangeDirectoryTreeNode.buildTree(from: filteredChangedFiles)
        switch sortOrder {
        case .path:
            return baseTree
        case .mostChanged:
            return Self.sortDirectoryNodesByDelta(baseTree)
        }
    }

    private static func isMoreChanged(
        _ lhs: AgentChangedFileItem,
        _ rhs: AgentChangedFileItem
    ) -> Bool {
        let lhsDelta = lhs.addedLines + lhs.deletedLines
        let rhsDelta = rhs.addedLines + rhs.deletedLines
        if lhsDelta != rhsDelta {
            return lhsDelta > rhsDelta
        }
        return lhs.relativePath.localizedStandardCompare(rhs.relativePath) == .orderedAscending
    }

    private static func sortDirectoryNodesByDelta(
        _ nodes: [AgentChangeDirectoryTreeNode]
    ) -> [AgentChangeDirectoryTreeNode] {
        nodes
            .map { node in
                AgentChangeDirectoryTreeNode(
                    directoryPath: node.directoryPath,
                    displayTitle: node.displayTitle,
                    children: sortDirectoryNodesByDelta(node.children),
                    files: node.files.sorted(by: Self.isMoreChanged)
                )
            }
            .sorted { lhs, rhs in
                let lhsDelta = lhs.totalAddedLines + lhs.totalDeletedLines
                let rhsDelta = rhs.totalAddedLines + rhs.totalDeletedLines
                if lhsDelta != rhsDelta {
                    return lhsDelta > rhsDelta
                }
                return lhs.displayTitle.localizedStandardCompare(rhs.displayTitle) == .orderedAscending
            }
    }

    package var totalAddedLines: Int {
        filteredChangedFiles.reduce(0) { $0 + $1.addedLines }
    }

    package var totalDeletedLines: Int {
        filteredChangedFiles.reduce(0) { $0 + $1.deletedLines }
    }

    // MARK: - Синхронные мутации и приёмники событий

    package func applySnapshot(_ snapshot: SourceControlSnapshot) {
        changedFiles = AgentChangedFileItem.sortDeterministically(snapshot.changedFiles)
        unpushedCommits = snapshot.unpushedCommits
        branchName = snapshot.branchName
        availableBranches = snapshot.availableBranches
        isolationMode = snapshot.isolationMode
        isGitRepository = snapshot.isGitRepository
    }

    package func upsertChangedFile(_ candidate: AgentChangedFileItem) {
        var updated = changedFiles
        _ = updated.upsertRuntimeItem(candidate)
        changedFiles = AgentChangedFileItem.sortDeterministically(updated)
    }

    package func expandCollapsedDiffRange(id rangeID: UUID) {
        guard let activeDiffDocument else { return }
        self.activeDiffDocument = activeDiffDocument.expandingCollapsedRange(id: rangeID)
    }

    package func closeActiveDiff() {
        activeDiffDocument = nil
    }

    package func clearActiveSession() {
        activeSessionID = nil
        activeDiffDocument = nil
        shadowDryRunOutcome = nil
        lastErrorMessage = nil
        applySnapshot(.empty)
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Асинхронные операции через порт

    package func scanChanges(sessionID: UUID? = nil) async {
        guard let targetSessionID = sessionID ?? activeSessionID else { return }
        if activeSessionID != targetSessionID {
            activeDiffDocument = nil
            shadowDryRunOutcome = nil
        }
        activeSessionID = targetSessionID
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.scanChanges(targetSessionID)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func loadFileDiff(for fileItem: AgentChangedFileItem) async {
        guard let targetSessionID = activeSessionID else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let document = try await port.loadFileDiff(targetSessionID, fileItem)
            guard activeSessionID == targetSessionID else { return }
            activeDiffDocument = document
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func revertFile(_ fileItem: AgentChangedFileItem) async {
        guard let targetSessionID = activeSessionID else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.revertFile(targetSessionID, fileItem)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
            if activeDiffDocument?.fileItem.runtimeIdentityKey == fileItem.runtimeIdentityKey {
                activeDiffDocument = nil
            }
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func revertAllChanges() async {
        guard let targetSessionID = activeSessionID else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.revertAllChanges(targetSessionID)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
            activeDiffDocument = nil
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func switchIsolationMode(_ mode: WorkspaceIsolationMode) async {
        guard let targetSessionID = activeSessionID else {
            isolationMode = mode
            return
        }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.switchIsolationMode(targetSessionID, mode)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func switchBranch(_ branchName: String) async {
        guard let targetSessionID = activeSessionID else {
            self.branchName = branchName
            return
        }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.switchBranch(targetSessionID, branchName)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func commitChanges(message: String) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let targetSessionID = activeSessionID, !trimmed.isEmpty else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.commitChanges(targetSessionID, trimmed)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
            activeDiffDocument = nil
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func pushCurrentBranch() async {
        guard let targetSessionID = activeSessionID else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.pushCurrentBranch(targetSessionID)
            guard activeSessionID == targetSessionID else { return }
            applySnapshot(snapshot)
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func runShadowDryRun(commandLine: String) async {
        guard let targetSessionID = activeSessionID else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let outcome = try await port.runShadowDryRun(targetSessionID, commandLine)
            guard activeSessionID == targetSessionID else { return }
            shadowDryRunOutcome = outcome
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func applyShadowDryRun() async {
        guard let targetSessionID = activeSessionID, let outcome = shadowDryRunOutcome else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let snapshot = try await port.applyShadowDryRun(targetSessionID, outcome.delta.id)
            guard activeSessionID == targetSessionID else { return }
            shadowDryRunOutcome = nil
            applySnapshot(snapshot)
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func discardShadowDryRun() async {
        guard let targetSessionID = activeSessionID, let outcome = shadowDryRunOutcome else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            try await port.discardShadowDryRun(targetSessionID, outcome.delta.id)
            guard activeSessionID == targetSessionID else { return }
            shadowDryRunOutcome = nil
        } catch {
            guard activeSessionID == targetSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> SourceControlStore {
        SourceControlStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            initialSnapshot: .previewSample,
            activeDiffDocument: PresentationPreviewSeeds.sampleDiffDocument,
            port: .previewMock
        )
    }
}

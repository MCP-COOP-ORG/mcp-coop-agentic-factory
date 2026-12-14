// ABOUTME: PresentationState/SourceControlStore.swift
// ROLE: Реактивный @Observable стор изменений рабочего дерева Git, мультифайловых диффов и Shadow dry-run.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и выполнение команд оболочки вне SourceControlActionPort.
// CONTEXT: Управляет реактивным состоянием контроля версий Git, отображая статус файлов и диффы в FeatureSourceControl.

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
package final class SourceControlStore: SessionScopedStore {
    package internal(set) var activeSessionID: UUID?
    package private(set) var changedFiles: [AgentChangedFileItem] {
        didSet { rebuildFilteredChangedFiles() }
    }

    package private(set) var filteredChangedFiles: [AgentChangedFileItem]
    package private(set) var selectedChangeKindFilter: AgentChangeKind?
    package private(set) var sortOrder: SourceControlSortOrder = .path
    package private(set) var unpushedCommits: [AgentUnpushedCommitItem]
    package private(set) var branchName: String?
    package private(set) var availableBranches: [String]
    package private(set) var isolationMode: WorkspaceIsolationMode
    package private(set) var isGitRepository: Bool
    package internal(set) var activeDiffDocument: AgentFileDiffDocument?
    package internal(set) var shadowDryRunOutcome: ShadowDryRunOutcome?
    package internal(set) var activeRaceOutcome: SpeculativeRaceOutcome?
    package internal(set) var selectedRaceCandidateID: UUID?
    package internal(set) var diffIntentMetadata: DiffIntentMetadata = .empty
    package internal(set) var commitPopoverNonce: Int = 0
    package internal(set) var hasPendingCommitPopoverRequest: Bool = false
    package private(set) var isBusy: Bool = false
    package internal(set) var lastErrorMessage: String?

    @ObservationIgnored let port: SourceControlActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter
    @ObservationIgnored private var activeBusyCount: Int = 0
    @ObservationIgnored var diffIntentGeneration: UInt64 = 0
    @ObservationIgnored var hasHydratedCurrentSnapshot: Bool = false
    @ObservationIgnored var snapshotCache = BoundedLRUCache<String, SourceControlSnapshot>(
        capacity: SessionCacheTokens.maxCachedWorkspaces
    )
    @ObservationIgnored var activeWorkspaceCacheKey: String?

    package init(
        activeSessionID: UUID? = nil,
        initialSnapshot: SourceControlSnapshot = .empty,
        activeDiffDocument: AgentFileDiffDocument? = nil,
        shadowDryRunOutcome: ShadowDryRunOutcome? = nil,
        port: SourceControlActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        let sortedFiles = AgentChangedFileItem.sortDeterministically(initialSnapshot.changedFiles)
        self.changedFiles = sortedFiles
        self.filteredChangedFiles = sortedFiles
        self.unpushedCommits = initialSnapshot.unpushedCommits
        self.branchName = initialSnapshot.branchName
        self.availableBranches = initialSnapshot.availableBranches
        self.isolationMode = initialSnapshot.isolationMode
        self.isGitRepository = initialSnapshot.isGitRepository
        self.activeDiffDocument = activeDiffDocument
        self.shadowDryRunOutcome = shadowDryRunOutcome
        self.port = port
        self.formatError = formatError
        self.hasHydratedCurrentSnapshot = initialSnapshot != .empty
    }

    // MARK: - Намерения фильтрации и сортировки

    package func setChangeKindFilter(_ kind: AgentChangeKind?) {
        guard selectedChangeKindFilter != kind else { return }
        selectedChangeKindFilter = kind
        rebuildFilteredChangedFiles()
    }

    package func setSortOrder(_ order: SourceControlSortOrder) {
        guard sortOrder != order else { return }
        sortOrder = order
        rebuildFilteredChangedFiles()
    }

    // MARK: - Вычисляемые проекции дерева изменений

    private func rebuildFilteredChangedFiles() {
        let filtered: [AgentChangedFileItem] = if let filter = selectedChangeKindFilter {
            changedFiles.filter { $0.kind == filter }
        } else {
            changedFiles
        }

        let resolved: [AgentChangedFileItem] = switch sortOrder {
        case .path:
            filtered
        case .mostChanged:
            filtered.sorted(by: Self.isMoreChanged)
        }

        if !Self.hasEquivalentChangedFiles(filteredChangedFiles, resolved) {
            filteredChangedFiles = resolved
        }
    }

    private static func hasEquivalentChangedFiles(
        _ lhs: [AgentChangedFileItem],
        _ rhs: [AgentChangedFileItem]
    ) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { $0.hasEquivalentContent(to: $1) }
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

    package func applySnapshot(_ snapshot: SourceControlSnapshot, updateCache: Bool = true) {
        let sortedFiles = AgentChangedFileItem.sortDeterministically(snapshot.changedFiles)
        if !Self.hasEquivalentChangedFiles(changedFiles, sortedFiles) {
            changedFiles = sortedFiles
        }
        if unpushedCommits != snapshot.unpushedCommits {
            unpushedCommits = snapshot.unpushedCommits
        }
        if branchName != snapshot.branchName {
            branchName = snapshot.branchName
        }
        if availableBranches != snapshot.availableBranches {
            availableBranches = snapshot.availableBranches
        }
        if isolationMode != snapshot.isolationMode {
            isolationMode = snapshot.isolationMode
        }
        if isGitRepository != snapshot.isGitRepository {
            isGitRepository = snapshot.isGitRepository
        }
        if updateCache {
            hasHydratedCurrentSnapshot = true
            syncCurrentSnapshotToCache()
        }
    }

    package func upsertChangedFile(_ candidate: AgentChangedFileItem) {
        var updated = changedFiles
        _ = updated.upsertRuntimeItem(candidate)
        changedFiles = AgentChangedFileItem.sortDeterministically(updated)
        hasHydratedCurrentSnapshot = true
        syncCurrentSnapshotToCache()
    }

    package func expandCollapsedDiffRange(id rangeID: UUID) {
        guard let activeDiffDocument else { return }
        self.activeDiffDocument = activeDiffDocument.expandingCollapsedRange(id: rangeID)
    }

    package func closeActiveDiff() {
        activeDiffDocument = nil
    }

    /// Увеличивает монотонный токен открытия поповера быстрого коммита Git и снимает скрывающий фильтр.
    package func requestOpenCommitPopover() {
        if filteredChangedFiles.isEmpty, !changedFiles.isEmpty {
            selectedChangeKindFilter = nil
            rebuildFilteredChangedFiles()
        }
        hasPendingCommitPopoverRequest = true
        commitPopoverNonce &+= 1
    }

    /// Однократно потребляет отложенный запрос открытия поповера коммита при наличии изменений.
    package func consumePendingCommitPopoverRequest() -> Bool {
        guard hasPendingCommitPopoverRequest else { return false }
        hasPendingCommitPopoverRequest = false
        return !changedFiles.isEmpty
    }

    package func clearActiveSession() {
        activeSessionID = nil
        activeWorkspaceCacheKey = nil
        hasHydratedCurrentSnapshot = false
        resetTransientSessionState()
        applySnapshot(.empty, updateCache: false)
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Асинхронные операции через порт

    package func scanChanges(sessionID: UUID? = nil) async {
        guard let targetSessionID = sessionID ?? activeSessionID else { return }
        if activeSessionID != targetSessionID {
            resetTransientSessionState(clearPopoverRequest: false)
        }
        activeSessionID = targetSessionID
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.scanChanges(targetSessionID) },
            onSuccess: { self.applySnapshot($0) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func loadFileDiff(for fileItem: AgentChangedFileItem) async {
        guard let targetSessionID = activeSessionID else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.loadFileDiff(targetSessionID, fileItem) },
            onSuccess: { self.activeDiffDocument = $0 },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func revertFile(_ fileItem: AgentChangedFileItem) async {
        guard let targetSessionID = activeSessionID else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.revertFile(targetSessionID, fileItem) },
            onSuccess: { snapshot in
                self.applySnapshot(snapshot)
                if self.activeDiffDocument?.fileItem.runtimeIdentityKey == fileItem.runtimeIdentityKey {
                    self.activeDiffDocument = nil
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func revertAllChanges() async {
        guard let targetSessionID = activeSessionID else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.revertAllChanges(targetSessionID) },
            onSuccess: { snapshot in
                self.applySnapshot(snapshot)
                self.activeDiffDocument = nil
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func switchIsolationMode(_ mode: WorkspaceIsolationMode) async {
        guard let targetSessionID = activeSessionID else {
            isolationMode = mode
            return
        }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.switchIsolationMode(targetSessionID, mode) },
            onSuccess: { self.applySnapshot($0) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func switchBranch(_ branchName: String) async {
        guard let targetSessionID = activeSessionID else {
            self.branchName = branchName
            return
        }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.switchBranch(targetSessionID, branchName) },
            onSuccess: { self.applySnapshot($0) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func commitChanges(message: String) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let targetSessionID = activeSessionID, !trimmed.isEmpty else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.commitChanges(targetSessionID, trimmed) },
            onSuccess: {
                self.applySnapshot($0)
                self.activeDiffDocument = nil
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func pushCurrentBranch() async {
        guard let targetSessionID = activeSessionID else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.pushCurrentBranch(targetSessionID) },
            onSuccess: { self.applySnapshot($0) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func runShadowDryRun(commandLine: String) async {
        guard let targetSessionID = activeSessionID else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.runShadowDryRun(targetSessionID, commandLine) },
            onSuccess: { self.shadowDryRunOutcome = $0 },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func applyShadowDryRun() async {
        guard let targetSessionID = activeSessionID, let outcome = shadowDryRunOutcome else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.applyShadowDryRun(targetSessionID, outcome.delta.id) },
            onSuccess: {
                self.shadowDryRunOutcome = nil
                self.applySnapshot($0)
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func discardShadowDryRun() async {
        guard let targetSessionID = activeSessionID, let outcome = shadowDryRunOutcome else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.discardShadowDryRun(targetSessionID, outcome.delta.id) },
            onSuccess: { _ in self.shadowDryRunOutcome = nil },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Обновляет метаданные намерений (`#H-N` и влияние на `.context/`) с защитой от устаревшего ответа другой сессии.
    package func refreshDiffIntentMetadata(for sessionID: UUID, paths: [String]) async {
        guard activeSessionID == sessionID else { return }
        diffIntentGeneration &+= 1
        let generation = diffIntentGeneration
        let normalizedPaths = ContextSteeringScope.canonicalUniquePaths(from: paths)
        guard !normalizedPaths.isEmpty else {
            diffIntentMetadata = .empty
            return
        }

        await performIfSessionActive(
            sessionID,
            operation: { await self.port.loadDiffIntentMetadata(sessionID, normalizedPaths) },
            onSuccess: {
                guard self.diffIntentGeneration == generation else { return }
                self.diffIntentMetadata = $0
            }
        )
    }

    func beginBusy() {
        activeBusyCount += 1
        isBusy = activeBusyCount > 0
    }

    func endBusy() {
        activeBusyCount = max(0, activeBusyCount - 1)
        isBusy = activeBusyCount > 0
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

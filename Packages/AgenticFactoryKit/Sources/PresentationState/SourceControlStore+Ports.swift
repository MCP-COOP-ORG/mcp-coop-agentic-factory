// ABOUTME: PresentationState/SourceControlStore+Ports.swift
// ROLE: Снимок рабочего дерева Git и Struct Witness порт действий SourceControlActionPort.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и вызовы системного git напрямую.
// CONTEXT: Изолирует SourceControlStore от операций с Git-репозиторием через типизированный порт действий.

package import Domain
package import Foundation

package extension SourceControlStore {
    /// Удаляет сессионный снимок Git-состояния при удалении сессии (для scratch-сессий).
    func evictSession(_ sessionID: UUID) {
        snapshotCache.remove(sessionID.uuidString)
        if activeSessionID == sessionID {
            hasHydratedCurrentSnapshot = false
        }
    }

    /// Синхронно переключает Git-стор на целевую сессию/проект с LRU-кэшированием снимков по корню проекта.
    func prepareForSessionSwitch(_ sessionID: UUID?, workspaceRootPath: String?) {
        if hasHydratedCurrentSnapshot,
           let previousKey = activeWorkspaceCacheKey ?? activeSessionID?.uuidString {
            snapshotCache.set(currentSourceControlSnapshot(), for: previousKey)
        }
        guard let sessionID else {
            clearActiveSession()
            return
        }
        let nextKey = workspaceRootPath ?? sessionID.uuidString
        guard activeWorkspaceCacheKey != nextKey || activeSessionID != sessionID else { return }

        activeSessionID = sessionID
        activeWorkspaceCacheKey = nextKey
        resetTransientSessionState()

        if let cached = snapshotCache.get(nextKey) {
            hasHydratedCurrentSnapshot = true
            applySnapshot(cached, updateCache: false)
        } else {
            hasHydratedCurrentSnapshot = false
            applySnapshot(.empty, updateCache: false)
        }
    }

    internal func resetTransientSessionState(clearPopoverRequest: Bool = true) {
        activeDiffDocument = nil
        shadowDryRunOutcome = nil
        activeRaceOutcome = nil
        selectedRaceCandidateID = nil
        diffIntentGeneration &+= 1
        diffIntentMetadata = .empty
        if clearPopoverRequest {
            hasPendingCommitPopoverRequest = false
        }
        lastErrorMessage = nil
    }

    internal func syncCurrentSnapshotToCache() {
        guard hasHydratedCurrentSnapshot,
              let cacheKey = activeWorkspaceCacheKey ?? activeSessionID?.uuidString else {
            return
        }
        snapshotCache.set(currentSourceControlSnapshot(), for: cacheKey)
    }

    private func currentSourceControlSnapshot() -> SourceControlSnapshot {
        SourceControlSnapshot(
            changedFiles: changedFiles,
            unpushedCommits: unpushedCommits,
            branchName: branchName,
            availableBranches: availableBranches,
            isolationMode: isolationMode,
            isGitRepository: isGitRepository
        )
    }
}

/// Консистентный срез рабочего дерева Git, неподтверждённых коммитов и режима изоляции чекаута.
package struct SourceControlSnapshot: Equatable {
    package var changedFiles: [AgentChangedFileItem]
    package var unpushedCommits: [AgentUnpushedCommitItem]
    package var branchName: String?
    package var availableBranches: [String]
    package var isolationMode: WorkspaceIsolationMode
    package var isGitRepository: Bool

    package init(
        changedFiles: [AgentChangedFileItem] = [],
        unpushedCommits: [AgentUnpushedCommitItem] = [],
        branchName: String? = nil,
        availableBranches: [String] = [],
        isolationMode: WorkspaceIsolationMode = .directCheckout,
        isGitRepository: Bool = false
    ) {
        self.changedFiles = changedFiles
        self.unpushedCommits = unpushedCommits
        self.branchName = branchName
        self.availableBranches = availableBranches
        self.isolationMode = isolationMode
        self.isGitRepository = isGitRepository
    }

    package static let empty = Self()

    package static let previewSample = Self(
        changedFiles: PresentationPreviewSeeds.sampleChangedFiles,
        unpushedCommits: PresentationPreviewSeeds.sampleUnpushedCommits,
        branchName: PresentationPreviewSeeds.sampleBranchName,
        availableBranches: [
            PresentationPreviewSeeds.sampleBranchName,
            "feature/header-breadcrumbs",
            "fix/sandbox-policy"
        ],
        isolationMode: .directCheckout,
        isGitRepository: true
    )
}

/// Гексагональный порт сканирования Git-диффов, отката правок, переключения worktree и Shadow CoW dry-run.
package struct SourceControlActionPort {
    package var scanChanges: @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot
    package var loadFileDiff: @MainActor (
        _ sessionID: UUID,
        _ fileItem: AgentChangedFileItem
    ) async throws -> AgentFileDiffDocument
    package var revertFile: @MainActor (
        _ sessionID: UUID,
        _ fileItem: AgentChangedFileItem
    ) async throws -> SourceControlSnapshot
    package var revertAllChanges: @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot
    package var switchIsolationMode: @MainActor (
        _ sessionID: UUID,
        _ mode: WorkspaceIsolationMode
    ) async throws -> SourceControlSnapshot
    package var switchBranch: @MainActor (
        _ sessionID: UUID,
        _ branchName: String
    ) async throws -> SourceControlSnapshot
    package var commitChanges: @MainActor (
        _ sessionID: UUID,
        _ message: String
    ) async throws -> SourceControlSnapshot
    package var pushCurrentBranch: @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot
    package var runShadowDryRun: @MainActor (
        _ sessionID: UUID,
        _ commandLine: String
    ) async throws -> ShadowDryRunOutcome?
    package var applyShadowDryRun: @MainActor (
        _ sessionID: UUID,
        _ deltaID: UUID
    ) async throws -> SourceControlSnapshot
    package var discardShadowDryRun: @MainActor (_ sessionID: UUID, _ deltaID: UUID) async throws -> Void
    package var loadDiffIntentMetadata: @MainActor (
        _ sessionID: UUID,
        _ relativePaths: [String]
    ) async -> DiffIntentMetadata
    package var applyRaceWinner: @MainActor (
        _ sessionID: UUID,
        _ raceID: UUID,
        _ candidateID: UUID
    ) async throws -> SourceControlSnapshot
    package var discardRace: @MainActor (_ sessionID: UUID, _ raceID: UUID) async throws -> Void
    package var loadRaceCandidateDiff: @MainActor (
        _ sessionID: UUID,
        _ raceID: UUID,
        _ candidateID: UUID
    ) async -> AgentFileDiffDocument?

    package init(
        scanChanges: @escaping @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot = { _ in
            .empty
        },
        loadFileDiff: @escaping @MainActor (
            _ sessionID: UUID,
            _ fileItem: AgentChangedFileItem
        ) async throws -> AgentFileDiffDocument = { _, fileItem in
            AgentFileDiffDocument(fileItem: fileItem, segments: [])
        },
        revertFile: @escaping @MainActor (
            _ sessionID: UUID,
            _ fileItem: AgentChangedFileItem
        ) async throws -> SourceControlSnapshot = { _, _ in .empty },
        revertAllChanges: @escaping @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot = { _ in
            .empty
        },
        switchIsolationMode: @escaping @MainActor (
            _ sessionID: UUID,
            _ mode: WorkspaceIsolationMode
        ) async throws -> SourceControlSnapshot = { _, mode in
            SourceControlSnapshot(isolationMode: mode)
        },
        switchBranch: @escaping @MainActor (
            _ sessionID: UUID,
            _ branchName: String
        ) async throws -> SourceControlSnapshot = { _, branchName in
            SourceControlSnapshot(branchName: branchName, availableBranches: [branchName], isGitRepository: true)
        },
        commitChanges: @escaping @MainActor (
            _ sessionID: UUID,
            _ message: String
        ) async throws -> SourceControlSnapshot = { _, _ in .empty },
        pushCurrentBranch: @escaping @MainActor (_ sessionID: UUID) async throws -> SourceControlSnapshot = { _ in
            .empty
        },
        runShadowDryRun: @escaping @MainActor (
            _ sessionID: UUID,
            _ commandLine: String
        ) async throws -> ShadowDryRunOutcome? = { _, _ in nil },
        applyShadowDryRun: @escaping @MainActor (
            _ sessionID: UUID,
            _ deltaID: UUID
        ) async throws -> SourceControlSnapshot = { _, _ in .empty },
        discardShadowDryRun: @escaping @MainActor (
            _ sessionID: UUID,
            _ deltaID: UUID
        ) async throws -> Void = { _, _ in },
        loadDiffIntentMetadata: @escaping @MainActor (
            _ sessionID: UUID,
            _ relativePaths: [String]
        ) async -> DiffIntentMetadata = { _, _ in .empty },
        applyRaceWinner: @escaping @MainActor (
            _ sessionID: UUID,
            _ raceID: UUID,
            _ candidateID: UUID
        ) async throws -> SourceControlSnapshot = { _, _, _ in .empty },
        discardRace: @escaping @MainActor (
            _ sessionID: UUID,
            _ raceID: UUID
        ) async throws -> Void = { _, _ in },
        loadRaceCandidateDiff: @escaping @MainActor (
            _ sessionID: UUID,
            _ raceID: UUID,
            _ candidateID: UUID
        ) async -> AgentFileDiffDocument? = { _, _, _ in nil }
    ) {
        self.scanChanges = scanChanges
        self.loadFileDiff = loadFileDiff
        self.revertFile = revertFile
        self.revertAllChanges = revertAllChanges
        self.switchIsolationMode = switchIsolationMode
        self.switchBranch = switchBranch
        self.commitChanges = commitChanges
        self.pushCurrentBranch = pushCurrentBranch
        self.runShadowDryRun = runShadowDryRun
        self.applyShadowDryRun = applyShadowDryRun
        self.discardShadowDryRun = discardShadowDryRun
        self.loadDiffIntentMetadata = loadDiffIntentMetadata
        self.applyRaceWinner = applyRaceWinner
        self.discardRace = discardRace
        self.loadRaceCandidateDiff = loadRaceCandidateDiff
    }

    package static let noop = Self()

    package static let previewMock = Self(
        scanChanges: { _ in .previewSample },
        loadFileDiff: { _, fileItem in
            PresentationPreviewSeeds.makeSampleDiffDocument(for: fileItem)
        },
        revertFile: { _, reverted in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.changedFiles.removeAll { $0.runtimeIdentityKey == reverted.runtimeIdentityKey }
            return snapshot
        },
        revertAllChanges: { _ in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.changedFiles = []
            return snapshot
        },
        switchIsolationMode: { _, mode in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.isolationMode = mode
            return snapshot
        },
        switchBranch: { _, branchName in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.branchName = branchName
            return snapshot
        },
        commitChanges: { _, _ in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.changedFiles = []
            return snapshot
        },
        pushCurrentBranch: { _ in
            var snapshot = SourceControlSnapshot.previewSample
            snapshot.unpushedCommits = []
            return snapshot
        },
        runShadowDryRun: { _, _ in PresentationPreviewSeeds.sampleShadowDryRunOutcome },
        applyShadowDryRun: { _, _ in .previewSample },
        loadDiffIntentMetadata: { _, relativePaths in
            let samplePath = relativePaths.first ?? PresentationPreviewSeeds.sampleChangedFiles[0].relativePath
            return DiffIntentMetadata(
                impact: DiffArchitecturalImpact(
                    affectedModuleIDs: ["mod-presentation-state"],
                    affectedContractIDs: ["con-workbench-udf"]
                ),
                attributionsByPath: [
                    samplePath: DiffFileAttribution(
                        handoffIDs: [HandoffID(sequenceNumber: 1)],
                        authorRoleSlugs: ["implementer"],
                        latestStatus: .completed,
                        latestHeadline: "Updated diff intent attribution"
                    )
                ]
            )
        }
    )
}

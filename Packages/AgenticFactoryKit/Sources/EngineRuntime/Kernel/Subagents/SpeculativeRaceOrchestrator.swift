// ABOUTME: EngineRuntime/Kernel/Subagents/SpeculativeRaceOrchestrator.swift
// ROLE: Актор-оркестратор спекулятивной гонки 2 параллельных APFS CoW-кандидатов с верификацией, оценкой судьи и гарантированной уборкой.
// BOUNDARIES: nonisolated Sendable-актор; запрещены @MainActor, SwiftUI, мутация живого воркспейса до applyWinner и создание .mcp-coop/ в проекте.
// CONTEXT: Управляет жизненным циклом race-клонов ShadowWorkspaceDryRunService и публикует SpeculativeRaceOutcome через RuntimeDomainEvent.

package import Domain
package import EngineSandbox
package import Foundation

/// Ошибки оркестрации спекулятивной гонки кандидатов APFS CoW.
enum SpeculativeRaceError: Error, LocalizedError, Sendable, Equatable {
    case raceNotFound(UUID)
    case candidateNotFound(UUID)
    case emptyCandidateResults

    var errorDescription: String? {
        switch self {
        case let .raceNotFound(raceID):
            "Speculative race not found: \(raceID.uuidString)"
        case let .candidateNotFound(candidateID):
            "Speculative race candidate not found: \(candidateID.uuidString)"
        case .emptyCandidateResults:
            "Speculative race produced no candidate results."
        }
    }
}

/// Результат выполнения одного изолированного кандидата спекулятивной гонки.
package struct SpeculativeRaceCandidateExecutionResult: Sendable, Equatable {
    package let modelDisplayName: String
    package let executedTier: SandboxTier
    package let totalTokens: Int
    package let summaryText: String

    package init(
        modelDisplayName: String,
        executedTier: SandboxTier = .seatbeltProcess,
        totalTokens: Int = 0,
        summaryText: String = ""
    ) {
        self.modelDisplayName = modelDisplayName
        self.executedTier = executedTier
        self.totalTokens = totalTokens
        self.summaryText = summaryText
    }
}

/// Конфигурация обработчиков запуска, верификации и оценки кандидатов спекулятивной гонки.
package struct SpeculativeRaceRunHooks: Sendable {
    package let candidateRunner: SpeculativeRaceOrchestrator.CandidateRunner
    package let verificationRunner: SpeculativeRaceOrchestrator.VerificationRunner?
    package let judgeScorer: SpeculativeRaceOrchestrator.JudgeScorer?

    package init(
        candidateRunner: @escaping SpeculativeRaceOrchestrator.CandidateRunner,
        verificationRunner: SpeculativeRaceOrchestrator.VerificationRunner? = nil,
        judgeScorer: SpeculativeRaceOrchestrator.JudgeScorer? = nil
    ) {
        self.candidateRunner = candidateRunner
        self.verificationRunner = verificationRunner
        self.judgeScorer = judgeScorer
    }
}

/// Оркестратор спекулятивной гонки ровно двух изолированных APFS CoW-кандидатов (`A` и `B`).
package actor SpeculativeRaceOrchestrator {
    package typealias CandidateRunner =
        @Sendable (_ candidateLabel: String, _ shadowRootURL: URL) async throws
            -> SpeculativeRaceCandidateExecutionResult
    package typealias VerificationRunner = @Sendable (_ shadowRootURL: URL) async -> SpeculativeRaceVerificationStatus
    package typealias JudgeScorer =
        @Sendable (
            _ candidateLabel: String,
            _ delta: ShadowExecutionDelta,
            _ verificationStatus: SpeculativeRaceVerificationStatus
        ) async -> Double?
    package typealias OutcomePublisher = @Sendable (UUID, SpeculativeRaceOutcome) -> Void

    private enum Tokens {
        static let candidateLabels = ["A", "B"]
        static let passedVerificationRank = 2
        static let skippedVerificationRank = 1
        static let failedVerificationRank = 0
        static let missingJudgeScoreRank: Double = -1.0
    }

    private struct ActiveRaceRecord: Sendable {
        let raceID: UUID
        let sessionID: UUID
        let liveWorkspaceRootURL: URL
        let cloneRootURLs: [URL]
        var outcome: SpeculativeRaceOutcome
    }

    private struct CandidateRunContext: Sendable {
        let sessionID: UUID
        let promptSummary: String
        let dryRunService: ShadowWorkspaceDryRunService
        let hooks: SpeculativeRaceRunHooks
    }

    private let shadowDryRunService: ShadowWorkspaceDryRunService
    private let publishOutcome: OutcomePublisher
    private var activeRacesByID: [UUID: ActiveRaceRecord] = [:]
    private var runningTasksByRaceID: [UUID: Task<[SpeculativeRaceCandidateResult], any Error>] = [:]

    package init(
        shadowDryRunService: ShadowWorkspaceDryRunService,
        publishOutcome: @escaping OutcomePublisher = { _, _ in }
    ) {
        self.shadowDryRunService = shadowDryRunService
        self.publishOutcome = publishOutcome
    }

    /// Возвращает пути всех активных CoW-клонов указанной сессии (для дизъюнктной проверки `ParallelAuthorBuildGate`).
    package func activeCloneRootPaths(for sessionID: UUID) -> [String] {
        activeRacesByID.values
            .filter { $0.sessionID == sessionID }
            .flatMap { $0.cloneRootURLs.map(\.path) }
    }

    /// Запускает параллельную гонку двух APFS CoW-кандидатов, не мутируя живой воркспейс.
    package func startRace(
        sessionID: UUID,
        liveWorkspaceRootURL: URL,
        promptSummary: String,
        hooks: SpeculativeRaceRunHooks
    ) async throws -> SpeculativeRaceOutcome {
        let raceID = UUID()
        let canonicalLiveRoot = liveWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        let leases = try await allocateCandidateLeases(raceID: raceID, liveRootURL: canonicalLiveRoot)
        let cloneURLs = leases.map(\.lease.shadowRootURL)

        let runningOutcome = SpeculativeRaceOutcome(
            raceID: raceID,
            sessionID: sessionID,
            candidates: [],
            recommendedCandidateID: nil,
            status: .running
        )
        activeRacesByID[raceID] = ActiveRaceRecord(
            raceID: raceID,
            sessionID: sessionID,
            liveWorkspaceRootURL: canonicalLiveRoot,
            cloneRootURLs: cloneURLs,
            outcome: runningOutcome
        )
        publishOutcome(sessionID, runningOutcome)

        let runContext = CandidateRunContext(
            sessionID: sessionID,
            promptSummary: promptSummary,
            dryRunService: shadowDryRunService,
            hooks: hooks
        )
        let raceTask = Task {
            try await Self.executeCandidatesInParallel(leases: leases, context: runContext)
        }
        runningTasksByRaceID[raceID] = raceTask
        defer { runningTasksByRaceID.removeValue(forKey: raceID) }

        do {
            let results = try await withTaskCancellationHandler {
                try await raceTask.value
            } onCancel: {
                raceTask.cancel()
            }
            try Task.checkCancellation()
            guard activeRacesByID[raceID] != nil else {
                throw CancellationError()
            }
            let readyOutcome = buildReadyOutcome(raceID: raceID, sessionID: sessionID, candidates: results)
            activeRacesByID[raceID]?.outcome = readyOutcome
            publishOutcome(sessionID, readyOutcome)
            return readyOutcome
        } catch {
            await handleRaceFailure(
                raceID: raceID,
                sessionID: sessionID,
                cloneURLs: cloneURLs,
                error: error
            )
            throw error
        }
    }

    private func handleRaceFailure(
        raceID: UUID,
        sessionID: UUID,
        cloneURLs: [URL],
        error: any Error
    ) async {
        let wasAlreadyDiscarded = activeRacesByID.removeValue(forKey: raceID) == nil
        await Self.discardClonesDetached(cloneURLs, using: shadowDryRunService)
        guard !wasAlreadyDiscarded else { return }
        let isCancelled = error is CancellationError || Task.isCancelled
        let terminalStatus: SpeculativeRaceStatus = isCancelled ? .discarded : .failed
        let terminalOutcome = SpeculativeRaceOutcome(
            raceID: raceID,
            sessionID: sessionID,
            candidates: [],
            recommendedCandidateID: nil,
            status: terminalStatus,
            errorMessage: isCancelled ? nil : error.localizedDescription
        )
        publishOutcome(sessionID, terminalOutcome)
    }

    /// Атомарно применяет дельту победившего кандидата к живому воркспейсу и удаляет все клоны гонки.
    package func applyWinner(raceID: UUID, candidateID: UUID) async throws -> ShadowExecutionDelta {
        guard let record = activeRacesByID[raceID] else {
            throw SpeculativeRaceError.raceNotFound(raceID)
        }
        guard let candidate = record.outcome.candidates.first(where: { $0.id == candidateID }) else {
            throw SpeculativeRaceError.candidateNotFound(candidateID)
        }

        try await shadowDryRunService.commitDeltaToWorkspace(
            candidate.delta,
            liveWorkspaceRootURL: record.liveWorkspaceRootURL
        )
        activeRacesByID.removeValue(forKey: raceID)
        await Self.discardClonesDetached(record.cloneRootURLs, using: shadowDryRunService)

        let appliedOutcome = SpeculativeRaceOutcome(
            raceID: raceID,
            sessionID: record.sessionID,
            candidates: record.outcome.candidates,
            recommendedCandidateID: candidateID,
            status: .applied
        )
        publishOutcome(record.sessionID, appliedOutcome)
        return candidate.delta
    }

    /// Удаляет оба CoW-клона активной гонки без изменения живого воркспейса.
    package func discardRace(raceID: UUID) async {
        runningTasksByRaceID.removeValue(forKey: raceID)?.cancel()
        guard let record = activeRacesByID.removeValue(forKey: raceID) else {
            return
        }
        await Self.discardClonesDetached(record.cloneRootURLs, using: shadowDryRunService)
        let discardedOutcome = SpeculativeRaceOutcome(
            raceID: raceID,
            sessionID: record.sessionID,
            candidates: record.outcome.candidates,
            recommendedCandidateID: record.outcome.recommendedCandidateID,
            status: .discarded
        )
        publishOutcome(record.sessionID, discardedOutcome)
    }

    /// Очищает все активные гонки и CoW-клоны для указанной сессии.
    package func cleanupRaces(for sessionID: UUID) async {
        let matchingIDs = activeRacesByID.values
            .filter { $0.sessionID == sessionID }
            .map(\.raceID)
        for raceID in matchingIDs {
            await discardRace(raceID: raceID)
        }
    }

    /// Гарантированно удаляет все активные гонки и CoW-клоны при завершении работы приложения.
    package func cleanupAllActiveRaces() async {
        for raceID in Array(activeRacesByID.keys) {
            await discardRace(raceID: raceID)
        }
    }

    /// Строит ленивый предпросмотр диффа для выбранного кандидата относительно живого воркспейса.
    package func makeDiffPreview(
        raceID: UUID,
        candidateID: UUID
    ) async -> (changedFiles: [AgentChangedFileItem], documentsByPath: [String: AgentFileDiffDocument])? {
        guard let record = activeRacesByID[raceID],
              let candidate = record.outcome.candidates.first(where: { $0.id == candidateID }) else {
            return nil
        }
        return await shadowDryRunService.makeDiffPreview(
            for: candidate.delta,
            liveWorkspaceRootURL: record.liveWorkspaceRootURL
        )
    }

    // MARK: - Приватные помощники клонирования, оценки и невосприимчивой к отмене очистки

    private func allocateCandidateLeases(
        raceID: UUID,
        liveRootURL: URL
    ) async throws -> [(label: String, lease: ShadowRaceCloneLease)] {
        var allocated: [(label: String, lease: ShadowRaceCloneLease)] = []
        do {
            for label in Tokens.candidateLabels {
                let lease = try await shadowDryRunService.createRaceClone(
                    raceID: raceID,
                    candidateID: UUID(),
                    from: liveRootURL
                )
                allocated.append((label, lease))
            }
            return allocated
        } catch {
            let createdURLs = allocated.map(\.lease.shadowRootURL)
            await Self.discardClonesDetached(createdURLs, using: shadowDryRunService)
            throw error
        }
    }

    private static func executeCandidatesInParallel(
        leases: [(label: String, lease: ShadowRaceCloneLease)],
        context: CandidateRunContext
    ) async throws -> [SpeculativeRaceCandidateResult] {
        try await withThrowingTaskGroup(of: SpeculativeRaceCandidateResult.self) { group in
            for entry in leases {
                group.addTask {
                    try await runSingleCandidate(entry: entry, context: context)
                }
            }
            var collected: [SpeculativeRaceCandidateResult] = []
            for try await candidate in group {
                collected.append(candidate)
            }
            return collected.sorted { $0.label < $1.label }
        }
    }

    private static func runSingleCandidate(
        entry: (label: String, lease: ShadowRaceCloneLease),
        context: CandidateRunContext
    ) async throws -> SpeculativeRaceCandidateResult {
        try Task.checkCancellation()
        let execution = try await context.hooks.candidateRunner(entry.label, entry.lease.shadowRootURL)
        try Task.checkCancellation()

        let delta = try await context.dryRunService.buildRaceDelta(
            lease: entry.lease,
            sessionID: context.sessionID,
            commandLine: context.promptSummary,
            executedTier: execution.executedTier
        )
        let verificationStatus: SpeculativeRaceVerificationStatus = if let verificationRunner = context.hooks
            .verificationRunner {
            await verificationRunner(entry.lease.shadowRootURL)
        } else {
            .skipped
        }
        let judgeScore: Double? = if let judgeScorer = context.hooks.judgeScorer {
            await judgeScorer(entry.label, delta, verificationStatus)
        } else {
            nil
        }
        return SpeculativeRaceCandidateResult(
            id: entry.lease.candidateID,
            label: entry.label,
            modelDisplayName: execution.modelDisplayName,
            delta: delta,
            verificationStatus: verificationStatus,
            judgeScore: judgeScore,
            totalTokens: execution.totalTokens,
            summaryText: execution.summaryText
        )
    }

    private func buildReadyOutcome(
        raceID: UUID,
        sessionID: UUID,
        candidates: [SpeculativeRaceCandidateResult]
    ) -> SpeculativeRaceOutcome {
        let recommended = candidates.min(by: Self.isPreferredCandidate)
        return SpeculativeRaceOutcome(
            raceID: raceID,
            sessionID: sessionID,
            candidates: candidates,
            recommendedCandidateID: recommended?.id,
            status: .readyForReview
        )
    }

    private static func isPreferredCandidate(
        _ lhs: SpeculativeRaceCandidateResult,
        _ rhs: SpeculativeRaceCandidateResult
    ) -> Bool {
        let lhsRank = verificationRank(lhs.verificationStatus)
        let rhsRank = verificationRank(rhs.verificationStatus)
        if lhsRank != rhsRank {
            return lhsRank > rhsRank
        }
        let lhsScore = lhs.judgeScore ?? Tokens.missingJudgeScoreRank
        let rhsScore = rhs.judgeScore ?? Tokens.missingJudgeScoreRank
        if lhsScore != rhsScore {
            return lhsScore > rhsScore
        }
        if lhs.totalTokens != rhs.totalTokens {
            return lhs.totalTokens < rhs.totalTokens
        }
        return lhs.label < rhs.label
    }

    private static func verificationRank(_ status: SpeculativeRaceVerificationStatus) -> Int {
        switch status {
        case .passed:
            Tokens.passedVerificationRank
        case .skipped:
            Tokens.skippedVerificationRank
        case .failed:
            Tokens.failedVerificationRank
        }
    }

    private static func discardClonesDetached(
        _ cloneURLs: [URL],
        using service: ShadowWorkspaceDryRunService
    ) async {
        guard !cloneURLs.isEmpty else { return }
        await Task.detached {
            for url in cloneURLs {
                await service.discardShadowDirectory(at: url)
            }
        }.value
    }
}

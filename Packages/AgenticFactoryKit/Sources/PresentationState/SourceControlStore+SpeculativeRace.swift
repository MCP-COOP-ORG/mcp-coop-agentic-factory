// ABOUTME: PresentationState/SourceControlStore+SpeculativeRace.swift
// ROLE: Состояние сравнения двух кандидатов спекулятивной гонки (Arena), переключение кандидатов и применение победителя.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямой файловый I/O; работает на @MainActor через SourceControlActionPort.
// CONTEXT: Расширение SourceControlStore для управления SpeculativeRaceOutcome и ленивой подгрузки диффа выбранного кандидата.

package import Domain
package import Foundation

package extension SourceControlStore {
    /// Текущий выбранный кандидат спекулятивной гонки (или рекомендованный по умолчанию).
    var selectedRaceCandidate: SpeculativeRaceCandidateResult? {
        activeRaceOutcome?.candidate(id: selectedRaceCandidateID)
    }

    /// Применяет обновление спекулятивной гонки с изоляцией по `activeSessionID`.
    func applySpeculativeRaceOutcome(_ outcome: SpeculativeRaceOutcome, for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        switch outcome.status {
        case .applied, .discarded:
            activeRaceOutcome = nil
            selectedRaceCandidateID = nil
        case .running, .readyForReview, .failed:
            activeRaceOutcome = outcome
            let stillValid = selectedRaceCandidateID.map { id in
                outcome.candidates.contains { $0.id == id }
            } ?? false
            if !stillValid {
                selectedRaceCandidateID = outcome.recommendedCandidateID ?? outcome.candidates.first?.id
            }
        }
    }

    /// Переключает выбранного кандидата в окне сравнения и подгружает его дифф и контекстные метаданные.
    func selectRaceCandidate(id: UUID) async {
        guard let sessionID = activeSessionID,
              let outcome = activeRaceOutcome,
              outcome.candidates.contains(where: { $0.id == id }) else {
            return
        }
        selectedRaceCandidateID = id
        await loadRaceCandidateDiffAndMetadata(sessionID: sessionID, raceID: outcome.raceID, candidateID: id)
    }

    /// Подгружает дифф и метаданные намерений (`#H-N` / `.context/`) для указанного кандидата гонки.
    func loadRaceCandidateDiffAndMetadata(sessionID: UUID, raceID: UUID, candidateID: UUID) async {
        guard activeSessionID == sessionID,
              let candidate = activeRaceOutcome?.candidates.first(where: { $0.id == candidateID }) else {
            return
        }
        let delta = candidate.delta
        let deltaPaths = delta.createdRelativePaths + delta.modifiedRelativePaths + delta.deletedRelativePaths
        async let diffLoad: AgentFileDiffDocument? = port.loadRaceCandidateDiff(sessionID, raceID, candidateID)
        await refreshDiffIntentMetadata(for: sessionID, paths: deltaPaths)
        let loadedDiff = await diffLoad
        guard activeSessionID == sessionID,
              activeRaceOutcome?.raceID == raceID,
              selectedRaceCandidateID == candidateID else {
            return
        }
        activeDiffDocument = loadedDiff
    }

    /// Атомарно применяет дельту выбранного кандидата в живой воркспейс и сбрасывает активную гонку.
    func applySelectedRaceWinner() async {
        guard let targetSessionID = activeSessionID,
              let outcome = activeRaceOutcome,
              let candidate = selectedRaceCandidate else {
            return
        }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.applyRaceWinner(targetSessionID, outcome.raceID, candidate.id) },
            onSuccess: { snapshot in
                self.activeRaceOutcome = nil
                self.selectedRaceCandidateID = nil
                self.activeDiffDocument = nil
                self.applySnapshot(snapshot)
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Отклоняет результаты обоих кандидатов и очищает временные CoW-клоны через порт.
    func discardActiveRace() async {
        guard let targetSessionID = activeSessionID, let outcome = activeRaceOutcome else { return }
        beginBusy()
        lastErrorMessage = nil
        defer { endBusy() }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.discardRace(targetSessionID, outcome.raceID) },
            onSuccess: { _ in
                self.activeRaceOutcome = nil
                self.selectedRaceCandidateID = nil
                self.activeDiffDocument = nil
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }
}

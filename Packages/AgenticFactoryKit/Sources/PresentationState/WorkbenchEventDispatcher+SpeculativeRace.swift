// ABOUTME: PresentationState/WorkbenchEventDispatcher+SpeculativeRace.swift
// ROLE: Маршрутизация RuntimeDomainEvent.speculativeRaceUpdated в SourceControlStore и автопоказ модалки Arena Comparison.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; работает на @MainActor через weak-ссылки сторов.
// CONTEXT: Расширение WorkbenchEventDispatcher для обработки результатов спекулятивной гонки APFS CoW.

import Domain
import Foundation

extension WorkbenchEventDispatcher {
    func handleSpeculativeRaceUpdated(sessionID: UUID, outcome: SpeculativeRaceOutcome) {
        sourceControl?.applySpeculativeRaceOutcome(outcome, for: sessionID)
        guard outcome.status == .readyForReview,
              sourceControl?.activeSessionID == sessionID else {
            return
        }
        modalRouter?.present(.shadowDryRunReview(sessionID: sessionID))
        guard let candidateID = sourceControl?.selectedRaceCandidate?.id else { return }
        Task { [weak sourceControl] in
            await sourceControl?.loadRaceCandidateDiffAndMetadata(
                sessionID: sessionID,
                raceID: outcome.raceID,
                candidateID: candidateID
            )
        }
    }
}

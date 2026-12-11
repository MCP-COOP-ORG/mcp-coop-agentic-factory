// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts+SpeculativeRace.swift
// ROLE: Боевые обработчики SourceControlActionPort для применения победителя, отката и загрузки диффа спекулятивной гонки.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые вызовы APFS вне SpeculativeRaceOrchestrator.
// CONTEXT: Связывает SourceControlStore с SpeculativeRaceOrchestrator в композиционном слое AppComposition.

import Domain
import EngineRuntime
import Foundation
import PresentationState

extension LiveOrchestrationAndInspectorPorts {
    static func makeApplyRaceWinnerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, UUID, UUID) async throws -> SourceControlSnapshot {
        { sessionID, raceID, candidateID in
            try await handleApplyRaceWinner(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                raceID: raceID,
                candidateID: candidateID
            )
        }
    }

    static func makeDiscardRaceHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, UUID) async -> Void {
        { _, raceID in
            await services.speculativeRaceOrchestrator.discardRace(raceID: raceID)
        }
    }

    static func makeLoadRaceCandidateDiffHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, UUID, UUID) async -> AgentFileDiffDocument? {
        { _, raceID, candidateID in
            await handleLoadRaceCandidateDiff(
                services: services,
                raceID: raceID,
                candidateID: candidateID
            )
        }
    }

    private static func handleApplyRaceWinner(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        raceID: UUID,
        candidateID: UUID
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        _ = try await services.speculativeRaceOrchestrator.applyWinner(
            raceID: raceID,
            candidateID: candidateID
        )
        services.kernel.readCacheStore.invalidateSession(sessionID)
        await coordinator.workbench?.orchestration.refreshContextGraph()
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func handleLoadRaceCandidateDiff(
        services: RuntimeServiceGraph,
        raceID: UUID,
        candidateID: UUID
    ) async -> AgentFileDiffDocument? {
        guard let preview = await services.speculativeRaceOrchestrator.makeDiffPreview(
            raceID: raceID,
            candidateID: candidateID
        ) else {
            return nil
        }
        return preview.changedFiles.first.flatMap { preview.documentsByPath[$0.relativePath] }
            ?? preview.documentsByPath.values.first
    }
}

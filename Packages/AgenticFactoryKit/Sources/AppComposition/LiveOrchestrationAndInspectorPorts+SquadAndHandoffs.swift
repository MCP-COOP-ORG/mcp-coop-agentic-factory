// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts+SquadAndHandoffs.swift
// ROLE: Фоновые @concurrent адаптеры для дерева отряда, пресетов сессии, роспуска агентов и ленивой загрузки конвертов #H-N.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Выносит squad/handoff I/O за пределы @MainActor, сохраняя нулевой синхронный ввод-вывод на Frame 0.

import Domain
import EngineRuntime
import Foundation
import SystemHarness

extension LiveOrchestrationAndInspectorPorts {
    /// Снимок гидратации живого отряда, пресета сессии и лёгких чипов хэндоффов `#H-N`.
    struct SquadAndHandoffsHydrationPayload: Sendable {
        let hiredAgents: [AgentInstanceDescriptor]
        let sessionPreset: SystemHarnessSessionPreset
        let handoffChips: [HandoffChipProjection]
        let squadPlanRoster: SquadPlanRoster?
    }

    /// Асинхронно гидратирует активных агентов дерева, пресет, чипы `#H-N` и план отряда вне `@MainActor`.
    @concurrent
    static func loadSquadAndHandoffsOffMainActor(
        sessionID: UUID?,
        turnOrchestrator: RuntimeTurnOrchestrator,
        kernel: AgentKernel
    ) async -> SquadAndHandoffsHydrationPayload {
        let defaultPreset = DefaultSystemHarnessProvider.shared.defaultSessionPreset
        guard let sessionID else {
            return SquadAndHandoffsHydrationPayload(
                hiredAgents: [],
                sessionPreset: defaultPreset,
                handoffChips: [],
                squadPlanRoster: nil
            )
        }

        if !kernel.handoffBlackboard.isSessionLoaded(sessionID) {
            _ = try? await kernel.handoffBlackboard.replaySession(sessionID)
        }
        let hiredAgents = turnOrchestrator.agentTreeRegistry.activeAgents(in: sessionID)
        let sessionPreset = turnOrchestrator.agentTreeRegistry.sessionPreset(in: sessionID) ?? defaultPreset
        let handoffChips = kernel.handoffBlackboard.chipProjections(sessionID: sessionID)
        let roster = turnOrchestrator.agentTreeRegistry.currentSquadRoster(sessionID: sessionID)
        let resolvedRoster: SquadPlanRoster? = roster.members.isEmpty ? nil : roster

        return SquadAndHandoffsHydrationPayload(
            hiredAgents: hiredAgents,
            sessionPreset: sessionPreset,
            handoffChips: handoffChips,
            squadPlanRoster: resolvedRoster
        )
    }

    /// Каскадно распускает выбранного субагента и его потомков в фоне вне `@MainActor`.
    @concurrent
    static func dismissAgentOffMainActor(
        sessionID: UUID?,
        agentID: AgentInstanceID,
        turnOrchestrator: RuntimeTurnOrchestrator
    ) async {
        guard let sessionID else { return }
        _ = await turnOrchestrator.dismissAgent(sessionID: sessionID, actorTag: agentID)
    }

    /// Инициализирует или обновляет стартовый пресет сессии в реестре дерева агентов вне `@MainActor`.
    @concurrent
    static func selectSessionPresetOffMainActor(
        sessionID: UUID?,
        preset: SystemHarnessSessionPreset,
        turnOrchestrator: RuntimeTurnOrchestrator
    ) async {
        guard let sessionID else { return }
        _ = turnOrchestrator.agentTreeRegistry.updateSessionPreset(
            sessionID: sessionID,
            preset: preset
        )
    }

    /// Лениво загружает полный конверт `HandoffEnvelope` из `SessionHandoffBlackboard` вне `@MainActor`.
    @concurrent
    static func loadFullHandoffEnvelopeOffMainActor(
        sessionID: UUID?,
        handoffID: HandoffID,
        kernel: AgentKernel
    ) async throws -> HandoffEnvelope? {
        guard let sessionID else { return nil }
        return try await kernel.handoffBlackboard.loadFullEnvelope(
            sessionID: sessionID,
            handoffID: handoffID
        )
    }
}

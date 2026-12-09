// ABOUTME: PresentationState/ChatSessionStore+HandoffsAndPlan.swift
// ROLE: Изолированное расширение ChatSessionStore для лёгких чипов хэндоффов (#H-N) и плана состава отряда по сессиям.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение тяжёлых HandoffEnvelope в ChatSessionStore.
// CONTEXT: Обеспечивает строгую S1/S2-изоляцию чипов хэндоффов и плана отряда через SessionLiveStateModel.

package import Domain
package import Foundation

package extension ChatSessionStore {
    /// Лёгкие паспорта хэндоффов текущей активной сессии, упорядоченные по `sequenceNumber`.
    var activeHandoffChips: [HandoffChipProjection] {
        activeLiveState.handoffChips
    }

    /// Текущий план состава и прогресса команды агентов активной сессии.
    var activeSquadPlanRoster: SquadPlanRoster? {
        activeLiveState.squadPlanRoster
    }

    /// Регистрирует опубликованный хэндофф-чип в целевой сессии с дедупликацией по `HandoffID` и сортировкой.
    func applyHandoffPublished(_ projection: HandoffChipProjection, sessionID: UUID? = nil) {
        mutateLiveState(for: sessionID) { model in
            var chips = model.handoffChips
            if let existingIndex = chips.firstIndex(where: { $0.id == projection.id }) {
                chips[existingIndex] = projection
            } else {
                chips.append(projection)
            }
            chips.sort { $0.id.sequenceNumber < $1.id.sequenceNumber }
            model.handoffChips = chips
        }
    }

    /// Обновляет план состава отряда для целевой сессии без утечки между `S1` и `S2`.
    func applySquadPlanUpdated(_ roster: SquadPlanRoster, sessionID: UUID? = nil) {
        mutateLiveState(for: sessionID) { model in
            model.squadPlanRoster = roster
        }
    }

    /// Гидратирует чипы хэндоффов и план отряда для указанной сессии при холодной загрузке без утечки между `S1` и
    /// `S2`.
    func hydrateHandoffsAndPlan(
        handoffChips: [HandoffChipProjection],
        squadPlanRoster: SquadPlanRoster?,
        sessionID: UUID?
    ) {
        guard let sessionID else { return }
        mutateLiveState(for: sessionID) { model in
            var chipsByID: [HandoffID: HandoffChipProjection] = [:]
            for chip in handoffChips {
                chipsByID[chip.id] = chip
            }
            model.handoffChips = chipsByID.values.sorted { $0.id.sequenceNumber < $1.id.sequenceNumber }
            model.squadPlanRoster = squadPlanRoster
        }
    }
}

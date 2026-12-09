// ABOUTME: PresentationState/DiagnosticsStore+Handoffs.swift
// ROLE: Ленивая дозагрузка полных конвертов HandoffEnvelope и регистрация чипов #H-N как артефактов инспектора.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямое чтение JSONL-диска; загрузка идёт строго через порт.
// CONTEXT: Изолирует кэш тяжёлых тел хэндоффов в DiagnosticsStore со сбросом при смене или очистке сессии.

package import Domain
package import Foundation

private enum HandoffArtifactTokens {
    static let fileExtension = ".json"
}

package extension DiagnosticsStore {
    /// Лениво загружает полный конверт `HandoffEnvelope` по требованию с кэшированием и stale-session guard.
    @discardableResult
    func loadHandoffEnvelopeIfNeeded(
        handoffID: HandoffID,
        sessionID: UUID? = nil
    ) async -> HandoffEnvelope? {
        if let cached = loadedHandoffEnvelopesByID[handoffID] {
            return cached
        }
        guard !loadingHandoffIDs.contains(handoffID) else {
            return nil
        }
        let targetSessionID = sessionID ?? activeSessionID
        if let sessionID, activeSessionID != sessionID {
            return nil
        }

        loadingHandoffIDs.insert(handoffID)
        defer { loadingHandoffIDs.remove(handoffID) }

        await performIfSessionActive(
            targetSessionID,
            operation: { try await self.port.loadFullHandoffEnvelope(targetSessionID, handoffID) },
            onSuccess: { envelope in
                if let envelope {
                    self.loadedHandoffEnvelopesByID[handoffID] = envelope
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
        return loadedHandoffEnvelopesByID[handoffID]
    }

    /// Регистрирует опубликованный хэндофф в списке артефактов инспектора с категорией `.handoff`.
    func upsertHandoffChipArtifact(_ projection: HandoffChipProjection, timestamp: Date = Date()) {
        upsertArtifact(
            AgentArtifactItem(
                fileName: "\(projection.id.rawValue)\(HandoffArtifactTokens.fileExtension)",
                kind: .handoff,
                timestamp: timestamp,
                actorTag: projection.authorAgentID
            )
        )
    }
}

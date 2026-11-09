//
//  SessionTelemetryContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистый доменный контракт персистентного двойного хранилища телеметрии токенов (per-session `telemetry-<agentCode>.jsonl` и глобальный `token-ledger.jsonl` — SDD AC-5, AC-6 / Clean Architecture / DIP / Sendable)
//

import Foundation

/// Контракт персистентного хранения записей телеметрии токенов в `~/.mcp-coop/sessions/<sessionID>/telemetry-<agentCode>.jsonl`
/// и сквозном аналитическом журнале `~/.mcp-coop/telemetry/token-ledger.jsonl` (`SDD AC-5, AC-6`).
nonisolated public protocol SessionTelemetryStoring: Sendable {
    /// Атомарно дописывает запись шага телеметрии в сессионный JSONL-файл агента и глобальный аналитический `token-ledger.jsonl`.
    func appendStepRecord(_ record: AgentTelemetryStepRecord) async throws

    /// Загружает все сохранённые записи шагов телеметрии указанного агента в рамках сессии.
    func loadStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag
    ) async throws -> [AgentTelemetryStepRecord]

    /// Удаляет записи телеметрии по списку откаченных `turnID` при выполнении `Undo` из сессионного файла и глобального журнала.
    func truncateStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) async throws
}

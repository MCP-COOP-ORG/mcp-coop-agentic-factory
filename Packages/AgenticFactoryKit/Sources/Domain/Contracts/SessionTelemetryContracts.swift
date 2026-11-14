// ABOUTME: Domain/Contracts/SessionTelemetryContracts.swift
// ROLE: Чистый контракт персистентного хранилища телеметрии шагов и токенов агента.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация файлового I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Контракт персистентного хранения записей телеметрии токенов в сессионном и глобальном журналах.
package protocol SessionTelemetryStoring: Sendable {
    /// Атомарно дописывает запись шага телеметрии в сессионный файл агента и глобальный журнал.
    func appendStepRecord(_ record: AgentTelemetryStepRecord) async throws

    /// Загружает все сохранённые записи шагов телеметрии указанного агента в рамках сессии.
    func loadStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag
    ) async throws -> [AgentTelemetryStepRecord]

    /// Удаляет записи телеметрии по списку откаченных `turnID` при отмене шагов Undo.
    func truncateStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) async throws
}

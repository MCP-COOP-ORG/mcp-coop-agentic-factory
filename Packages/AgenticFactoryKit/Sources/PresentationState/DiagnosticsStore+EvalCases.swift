// ABOUTME: PresentationState/DiagnosticsStore+EvalCases.swift
// ROLE: Расширение DiagnosticsStore для ручной фиксации записей журнала рантайма в Golden Dataset.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; запись кейса делегируется через DiagnosticsActionPort.
// CONTEXT: Связывает кнопку пометки лога в FeatureDiagnostics с фоновым хранилищем регрессионных кейсов.

package import Domain
package import Foundation

package extension DiagnosticsStore {
    /// Фиксирует запись журнала рантайма как регрессионный кейс Golden Dataset и помечает её ID в сторе.
    @discardableResult
    func flagLogAsEvalCase(
        _ log: AgentRuntimeLogRecord,
        note: String? = nil
    ) async -> EvalGoldenCase? {
        lastErrorMessage = nil
        do {
            let captured = try await port.flagLogAsEvalCase(log, note)
            flaggedEvalCaseIDByLogID[log.id] = captured.id
            flaggedEvalLogIDs.insert(log.id)
            return captured
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }

    /// Снимает отметку регрессионного кейса с логов, привязанных к удалённому кейсу Golden Dataset.
    func unflagEvalCase(caseID: UUID) {
        let matchingLogIDs = flaggedEvalCaseIDByLogID.compactMap { logID, storedCaseID in
            storedCaseID == caseID ? logID : nil
        }
        for logID in matchingLogIDs {
            flaggedEvalCaseIDByLogID.removeValue(forKey: logID)
            flaggedEvalLogIDs.remove(logID)
        }
    }

    /// Снимает все отметки регрессионных кейсов после полной очистки Golden Dataset.
    func clearFlaggedEvalCases() {
        flaggedEvalCaseIDByLogID.removeAll()
        flaggedEvalLogIDs.removeAll()
    }
}

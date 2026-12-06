// ABOUTME: PresentationState/DiagnosticsStore+EvalCases.swift
// ROLE: Расширение DiagnosticsStore для ручной фиксации записей журнала рантайма в Golden Dataset.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; запись кейса делегируется через DiagnosticsActionPort.
// CONTEXT: Связывает кнопку пометки лога в FeatureDiagnostics с фоновым хранилищем регрессионных кейсов.

package import Domain
import Foundation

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
            flaggedEvalLogIDs.insert(log.id)
            return captured
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }
}

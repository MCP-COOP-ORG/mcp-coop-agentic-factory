// ABOUTME: PresentationState/DiagnosticsStore+SecurityAudit.swift
// ROLE: Расширение DiagnosticsStore для управления аудитом безопасности: журнал нарушений Zero-Trust, инспекция Egress и вердикты.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; все данные аудита поступают через DiagnosticsActionPort.
// CONTEXT: Расширяет DiagnosticsStore реактивным состоянием для экрана аудита безопасности песочницы в FeatureDiagnostics.

package import Domain
import Foundation

package extension DiagnosticsStore {
    /// Количество зафиксированных инцидентов безопасности в текущем буфере.
    var blockedSecurityEventsCount: Int {
        securityAuditEvents.count
    }

    /// Синхронно добавляет новое событие аудита в начало буфера (newest-first).
    func appendSecurityAuditEvent(_ event: SecurityAuditEvent) {
        securityAuditEvents.removeAll { $0.id == event.id }
        securityAuditEvents.insert(event, at: 0)
        if securityAuditEvents.count > maxRetainedLogEntries {
            securityAuditEvents.removeLast(securityAuditEvents.count - maxRetainedLogEntries)
        }
    }

    /// Загружает сохранённый журнал аудита безопасности через `DiagnosticsActionPort` с защитой от гонок переключения.
    func loadSecurityAuditEvents() async {
        let requestedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            let loaded = try await port.loadSecurityAuditEvents(requestedSessionID)
            guard activeSessionID == requestedSessionID else { return }
            securityAuditEvents = sortAndLimitSecurityAuditEvents(loaded)
        } catch {
            guard activeSessionID == requestedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    /// Очищает буфер и персистентный журнал аудита безопасности.
    func clearSecurityAuditEventsPersisting() async {
        securityAuditEvents.removeAll()
        lastErrorMessage = nil
        do {
            try await port.clearSecurityAuditEvents(activeSessionID)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    internal func sortAndLimitSecurityAuditEvents(_ events: [SecurityAuditEvent]) -> [SecurityAuditEvent] {
        Array(
            events
                .enumerated()
                .sorted { lhs, rhs in
                    if lhs.element.timestamp != rhs.element.timestamp {
                        return lhs.element.timestamp > rhs.element.timestamp
                    }
                    return lhs.offset > rhs.offset
                }
                .prefix(maxRetainedLogEntries)
                .map(\.element)
        )
    }
}

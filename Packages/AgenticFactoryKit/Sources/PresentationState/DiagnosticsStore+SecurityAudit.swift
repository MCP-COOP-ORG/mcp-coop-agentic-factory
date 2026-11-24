// ABOUTME: PresentationState/DiagnosticsStore+SecurityAudit.swift
// ROLE: Расширение DiagnosticsStore для буферизации, фильтрации и загрузки событий SecurityAuditEvent.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямые операции с файловой системой.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
import Foundation

package extension DiagnosticsStore {
    /// Отфильтрованные события аудита безопасности (newest-first).
    var filteredSecurityAuditEvents: [SecurityAuditEvent] {
        guard let selectedSecurityAuditKindFilter else {
            return securityAuditEvents
        }
        return securityAuditEvents.filter { $0.kind == selectedSecurityAuditKindFilter }
    }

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

    /// Загружает сохранённый журнал аудита безопасности через `DiagnosticsActionPort`.
    func loadSecurityAuditEvents() async {
        lastErrorMessage = nil
        do {
            let loaded = try await port.loadSecurityAuditEvents(activeSessionID)
            securityAuditEvents = sortAndLimitSecurityAuditEvents(loaded)
        } catch {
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

// ABOUTME: Domain/Entities/AgentLogModels.swift
// ROLE: Доменные модели структурированного потока логов работы ИИ-агента (AgentLogLevel, AgentLogCategory, AgentLogEntry).
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и форматирование дат для UI.
// CONTEXT: Модуль Domain (Entities) пакета AgenticFactoryKit для диагностики активности агентов сессии.

package import Foundation

/// Категории (уровни важности) записей в потоке диагностических логов агента.
package enum AgentLogLevel: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case success
    case info
    case warning
    case error

    package var id: String {
        rawValue
    }
}

/// Семантическая категория записи в пользовательском потоке активности агентов.
package enum AgentLogCategory: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case toolExecution
    case userHook
    case subagent
    case llmResilience
    case userIntervention
    case turnCompleted
    case agentError
    case general
}

/// Доменная модель отдельной записи в потоке логов работы ИИ-агента, разделяющая единую схему с
/// `AgentRuntimeLogRecord`.
package struct AgentLogEntry: InspectorCriterionAssociable, Sendable, Equatable {
    package let runtimeRecord: AgentRuntimeLogRecord

    package var id: UUID {
        runtimeRecord.id
    }

    package var level: AgentLogLevel {
        runtimeRecord.level
    }

    package var actorTag: AgentActorTag {
        runtimeRecord.actorTag
    }

    package var message: String {
        runtimeRecord.message
    }

    // periphery:ignore
    package var timestamp: Date {
        runtimeRecord.timestamp
    }

    // periphery:ignore
    package var turnID: UUID? {
        runtimeRecord.turnID
    }

    // periphery:ignore
    package var category: AgentLogCategory {
        runtimeRecord.category
    }

    package var diagnosticCode: RuntimeDiagnosticCode? {
        runtimeRecord.diagnosticCode
    }

    package var details: String? {
        runtimeRecord.details
    }

    package var durationMilliseconds: Int? {
        runtimeRecord.durationMilliseconds
    }

    // periphery:ignore
    package var criterion: AgentLogLevel {
        runtimeRecord.level
    }

    /// Признак наличия раскрываемых технических подробностей для Progressive Disclosure.
    package var hasExpandableDetails: Bool {
        guard let details else { return false }
        return !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Создаёт запись лога из сериализуемой записи лога рантайма.
    package init(runtimeRecord: AgentRuntimeLogRecord) {
        self.runtimeRecord = runtimeRecord
    }

    // periphery:ignore
    package init(
        id: UUID = UUID(),
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String,
        timestamp: Date = Date(),
        turnID: UUID? = nil,
        category: AgentLogCategory = .general,
        diagnosticCode: RuntimeDiagnosticCode? = nil,
        details: String? = nil,
        durationMilliseconds: Int? = nil
    ) {
        self.runtimeRecord = AgentRuntimeLogRecord(
            id: id,
            level: level,
            actorTag: actorTag,
            message: message,
            timestamp: timestamp,
            turnID: turnID,
            category: category,
            diagnosticCode: diagnosticCode,
            details: details,
            durationMilliseconds: durationMilliseconds
        )
    }
}

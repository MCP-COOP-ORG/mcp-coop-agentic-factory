// ABOUTME: Domain/Entities/EvalGoldenCaseModels.swift
// ROLE: Чистые доменные модели «плохих кейсов» (Golden Dataset) для регрессионной оценки агента.
// BOUNDARIES: Запрещены UI-фреймворки, файловый I/O и хранение сырых секретов; только Sendable/Codable DTO.
// CONTEXT: Связывает фоновый авто-захват в EngineRuntime, управление в Settings/Diagnostics и экспорт JSONL для EvalCLI.

package import Foundation

/// Источник попадания хода агента в локальный регрессионный Golden Dataset.
package enum EvalCaseOrigin: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case undo
    case foremanLoop
    case toolSchemaError
    case manual
}

/// Обезличенный шаг вызова инструмента внутри сохранённой траектории хода.
package struct EvalToolTraceStep: Sendable, Equatable, Hashable, Codable {
    package let toolName: String
    package let argumentsSummary: String
    package let succeeded: Bool
    package let errorCode: String?

    package init(
        toolName: String,
        argumentsSummary: String,
        succeeded: Bool,
        errorCode: String? = nil
    ) {
        self.toolName = toolName
        self.argumentsSummary = argumentsSummary
        self.succeeded = succeeded
        self.errorCode = errorCode
    }
}

/// Метаданные контекста и идентификации регрессионного кейса.
package struct EvalGoldenCaseMetadata: Sendable, Equatable, Hashable, Codable {
    package let sessionID: UUID?
    package let turnID: UUID?
    package let modelIdentifier: String?
    package let role: AgentModelModuleKind?

    package init(
        sessionID: UUID? = nil,
        turnID: UUID? = nil,
        modelIdentifier: String? = nil,
        role: AgentModelModuleKind? = nil
    ) {
        self.sessionID = sessionID
        self.turnID = turnID
        self.modelIdentifier = modelIdentifier
        self.role = role
    }
}

/// Запись проблемного хода агента, очищенная от секретов и готовая к экспорту в JSONL для `make eval`.
package struct EvalGoldenCase: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let origin: EvalCaseOrigin
    package let createdAt: Date
    package let metadata: EvalGoldenCaseMetadata
    package let promptSummary: String
    package let toolTrace: [EvalToolTraceStep]
    package let diagnosticSummary: String
    package let userNote: String?
    package let deduplicationKey: String

    package init(
        id: UUID = UUID(),
        origin: EvalCaseOrigin,
        createdAt: Date = Date(),
        metadata: EvalGoldenCaseMetadata,
        promptSummary: String,
        toolTrace: [EvalToolTraceStep] = [],
        diagnosticSummary: String,
        userNote: String? = nil,
        deduplicationKey: String? = nil
    ) {
        self.id = id
        self.origin = origin
        self.createdAt = createdAt
        self.metadata = metadata
        self.promptSummary = promptSummary
        self.toolTrace = toolTrace
        self.diagnosticSummary = diagnosticSummary
        self.userNote = userNote
        self.deduplicationKey = deduplicationKey ?? Self.makeDeduplicationKey(
            sessionID: metadata.sessionID,
            turnID: metadata.turnID,
            origin: origin
        )
    }

    package static func makeDeduplicationKey(
        sessionID: UUID?,
        turnID: UUID?,
        origin: EvalCaseOrigin
    ) -> String {
        let sessionPart = sessionID?.uuidString ?? "none"
        let turnPart = turnID?.uuidString ?? "none"
        return "\(sessionPart):\(turnPart):\(origin.rawValue)"
    }
}

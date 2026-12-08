// ABOUTME: EngineRuntime/Kernel/Orchestration/AgentActivityLogger.swift
// ROLE: Единая фабрика структурированных пользовательских логов активности агентов по 4-уровневому контракту.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/DesignSystem и хранение изменяемого состояния (чистый Sendable struct).
// CONTEXT: Модуль EngineRuntime (Kernel/Orchestration) — централизованные правила фильтрации шума и форматирования Activity Flow.

package import Domain
package import Foundation

/// Единый stateless-координатор формирования пользовательских записей Activity Flow (4 уровня без шума).
package struct AgentActivityLogger: Sendable {
    private enum Tokens {
        static let maxDetailsCharacters = 600
        static let maxCommandSummaryCharacters = 80
        static let truncationSuffix = "…"
        static let newline = AgentToolTokens.newlineString
        static let space = HarnessTokens.spaceSeparator
    }

    package init() {}

    /// Строит запись о выполненной или упавшей команде/инструменте агента (`info` или `error`).
    package func makeToolExecutionRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        toolName: String,
        target: String?,
        isError: Bool,
        details: String?,
        durationMilliseconds: Int?
    ) -> AgentRuntimeLogRecord {
        let code: RuntimeDiagnosticCode = isError
            ? .toolFailed(toolName: toolName, target: target)
            : .toolExecuted(toolName: toolName, target: target)
        return AgentRuntimeLogRecord(
            level: isError ? .error : .info,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: isError ? .agentError : .toolExecution,
            diagnosticCode: code,
            details: Self.normalizedDetails(details),
            durationMilliseconds: durationMilliseconds
        )
    }

    /// Строит запись для пользовательского (непустого) внешнего хука; встроенные системные хуки подавляются (`nil`).
    package func makeExternalHookRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        descriptor: AgentHookDescriptor,
        decision: AgentHookDecision
    ) -> AgentRuntimeLogRecord? {
        guard case .externalScript = descriptor.source else {
            return nil
        }
        let hookLabel = descriptor.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? descriptor.id
            : descriptor.title
        let isBlocked = !decision.isAllowed
        let code: RuntimeDiagnosticCode = isBlocked
            ? .userHookBlocked(hookName: hookLabel)
            : .userHookExecuted(hookName: hookLabel)
        return AgentRuntimeLogRecord(
            level: isBlocked ? .warning : .info,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: isBlocked ? .userIntervention : .userHook,
            diagnosticCode: code,
            details: Self.normalizedDetails(decision.reason ?? decision.contextSummary)
        )
    }

    /// Строит запись о запросе подтверждения команды пользователем (`warning`).
    package func makeApprovalRequiredRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        commandLine: String,
        reasons: [String]
    ) -> AgentRuntimeLogRecord {
        let summary = Self.compactCommandSummary(commandLine)
        let code = RuntimeDiagnosticCode.approvalRequired(commandSummary: summary)
        let detailsText = reasons.isEmpty ? commandLine : ([commandLine] + reasons).joined(separator: Tokens.newline)
        return AgentRuntimeLogRecord(
            level: .warning,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .userIntervention,
            diagnosticCode: code,
            details: Self.normalizedDetails(detailsText)
        )
    }

    /// Строит запись об отклонении команды политикой или пользователем (`warning`).
    package func makeApprovalDeniedRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        commandLine: String,
        reason: String
    ) -> AgentRuntimeLogRecord {
        let summary = Self.compactCommandSummary(commandLine)
        let code = RuntimeDiagnosticCode.approvalDenied(commandSummary: summary)
        return AgentRuntimeLogRecord(
            level: .warning,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .userIntervention,
            diagnosticCode: code,
            details: Self.normalizedDetails(reason)
        )
    }

    /// Строит запись о паузе rate-limit или переключении на фолбэк-модель (`info`).
    package func makeLLMResilienceRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        code: RuntimeDiagnosticCode,
        details: String? = nil
    ) -> AgentRuntimeLogRecord {
        AgentRuntimeLogRecord(
            level: .info,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .llmResilience,
            diagnosticCode: code,
            details: Self.normalizedDetails(details)
        )
    }

    /// Строит запись о финальном сбое запроса к LLM (`error`).
    package func makeLLMFailureRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        code: RuntimeDiagnosticCode,
        technicalDetails: String?
    ) -> AgentRuntimeLogRecord {
        AgentRuntimeLogRecord(
            level: .error,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .agentError,
            diagnosticCode: code,
            details: Self.normalizedDetails(technicalDetails)
        )
    }

    /// Строит запись о завершении хода: `success` строго для `[MA]`, `info` для саб-агентов `[SA-N]`.
    package func makeTurnCompletedRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        commandCount: Int,
        durationMilliseconds: Int
    ) -> AgentRuntimeLogRecord {
        if !actorTag.isDefaultRoot {
            let code = RuntimeDiagnosticCode.subagentCompleted(agentCode: actorTag.code)
            return AgentRuntimeLogRecord(
                level: .info,
                actorTag: actorTag,
                message: code.defaultTechnicalMessage,
                turnID: turnID,
                category: .subagent,
                diagnosticCode: code,
                durationMilliseconds: durationMilliseconds
            )
        }
        let code = RuntimeDiagnosticCode.turnCompleted(
            commandCount: commandCount,
            durationMilliseconds: durationMilliseconds
        )
        return AgentRuntimeLogRecord(
            level: .success,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .turnCompleted,
            diagnosticCode: code,
            durationMilliseconds: durationMilliseconds
        )
    }

    /// Строит запись о сбое хода агента (`error`).
    package func makeTurnFailedRecord(
        actorTag: AgentActorTag,
        turnID: UUID? = nil,
        technicalReason: String?
    ) -> AgentRuntimeLogRecord {
        let code = RuntimeDiagnosticCode.turnFailed
        return AgentRuntimeLogRecord(
            level: .error,
            actorTag: actorTag,
            message: code.defaultTechnicalMessage,
            turnID: turnID,
            category: .agentError,
            diagnosticCode: code,
            details: Self.normalizedDetails(technicalReason)
        )
    }

    /// Обогащает произвольную запись общим `turnID`, если он ещё не проставлен.
    package func attachingTurnID(_ turnID: UUID, to record: AgentRuntimeLogRecord) -> AgentRuntimeLogRecord {
        guard record.turnID == nil else { return record }
        return AgentRuntimeLogRecord(
            id: record.id,
            level: record.level,
            actorTag: record.actorTag,
            message: record.message,
            timestamp: record.timestamp,
            turnID: turnID,
            category: record.category,
            diagnosticCode: record.diagnosticCode,
            details: record.details,
            durationMilliseconds: record.durationMilliseconds
        )
    }

    // MARK: - Вспомогательная нормализация

    private static func normalizedDetails(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        if trimmed.count <= Tokens.maxDetailsCharacters {
            return trimmed
        }
        return String(trimmed.prefix(Tokens.maxDetailsCharacters)) + Tokens.truncationSuffix
    }

    private static func compactCommandSummary(_ commandLine: String) -> String {
        let singleLine = commandLine
            .replacingOccurrences(of: Tokens.newline, with: Tokens.space)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count <= Tokens.maxCommandSummaryCharacters {
            return singleLine
        }
        return String(singleLine.prefix(Tokens.maxCommandSummaryCharacters)) + Tokens.truncationSuffix
    }
}

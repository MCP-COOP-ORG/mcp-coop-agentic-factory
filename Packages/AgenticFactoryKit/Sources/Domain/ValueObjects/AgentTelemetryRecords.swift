// ABOUTME: Domain/ValueObjects/AgentTelemetryRecords.swift
// ROLE: Атомарная запись вызова LLM (AgentTelemetryStepRecord), сводка хода и снимок телеметрии сессии.
// BOUNDARIES: Запрещены файловые I/O операции записи JSONL и сетевые OTel-транспорты.
// CONTEXT: Канонические записи шагов, ходов и сессионной телеметрии для мониторинга затрат токенов.

package import Foundation

/// Статус завершения шага LLM.
package enum AgentTelemetryStepFinishStatus: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case completed
    case toolCalls = "tool_calls"
    case failed
    case cancelled
}

/// Плоская каноническая запись одного вызова LLM для сериализации в JSONL (OpenTelemetry GenAI).
package struct AgentTelemetryStepRecord: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let schemaVersion: String
    package let id: UUID
    package let timestamp: Date
    package let projectID: UUID?
    package let projectName: String
    package let sessionID: UUID
    package let turnID: UUID
    package let turnIndex: Int
    package let promptPreview: String
    package let stepIndex: Int
    package let agentActor: AgentActorTag
    package let engineeringMode: AgentEngineeringMode
    package let moduleKind: AgentModelModuleKind
    package let providerKind: String
    package let modelID: String
    package let modelDisplayName: String
    package let usage: LLMTokenUsage
    package let systemPromptTokens: Int
    package let declaredToolCount: Int
    package let toolCallsEmittedCount: Int
    package let ttftMilliseconds: Int
    package let durationMilliseconds: Int
    package let finishStatus: AgentTelemetryStepFinishStatus
    package let cacheAnalytics: AgentStepCacheAnalytics
    package let toolExecutionDurationMilliseconds: Int?
    package let toolFailuresCount: Int?
    // swiftlint:disable:next discouraged_optional_boolean
    package let wasFailoverAttempt: Bool?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case id
        case timestamp
        case projectID = "project_id"
        case projectName = "project_name"
        case sessionID = "session_id"
        case turnID = "turn_id"
        case turnIndex = "turn_index"
        case promptPreview = "prompt_preview"
        case stepIndex = "step_index"
        case agentActor = "agent_actor"
        case engineeringMode = "engineering_mode"
        case moduleKind = "module_kind"
        case providerKind = "provider_kind"
        case modelID = "model_id"
        case modelDisplayName = "model_display_name"
        case usage
        case systemPromptTokens = "system_prompt_tokens"
        case declaredToolCount = "declared_tool_count"
        case toolCallsEmittedCount = "tool_calls_emitted_count"
        case ttftMilliseconds = "ttft_ms"
        case durationMilliseconds = "duration_ms"
        case finishStatus = "finish_status"
        case cacheAnalytics = "cache_analytics"
        case toolExecutionDurationMilliseconds = "tool_duration_ms"
        case toolFailuresCount = "tool_failures_count"
        case wasFailoverAttempt = "was_failover"
    }

    package init(
        schemaVersion: String = AgentTelemetryTokens.schemaVersion,
        id: UUID = UUID(),
        timestamp: Date = Date(),
        projectID: UUID? = nil,
        projectName: String,
        sessionID: UUID,
        turnID: UUID,
        turnIndex: Int,
        promptPreview: String,
        stepIndex: Int,
        agentActor: AgentActorTag,
        engineeringMode: AgentEngineeringMode,
        moduleKind: AgentModelModuleKind,
        providerKind: String,
        modelID: String,
        modelDisplayName: String,
        usage: LLMTokenUsage,
        systemPromptTokens: Int,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheAnalytics: AgentStepCacheAnalytics = .zero,
        toolExecutionDurationMilliseconds: Int? = nil,
        toolFailuresCount: Int? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        wasFailoverAttempt: Bool? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.timestamp = timestamp
        self.projectID = projectID
        self.projectName = projectName
        self.sessionID = sessionID
        self.turnID = turnID
        self.turnIndex = max(1, turnIndex)
        self.promptPreview = AgentTelemetryTokens.makePromptPreview(promptPreview)
        self.stepIndex = max(1, stepIndex)
        self.agentActor = agentActor
        self.engineeringMode = engineeringMode
        self.moduleKind = moduleKind
        self.providerKind = providerKind
        self.modelID = modelID
        self.modelDisplayName = modelDisplayName
        self.usage = usage
        self.systemPromptTokens = max(0, systemPromptTokens)
        self.declaredToolCount = max(0, declaredToolCount)
        self.toolCallsEmittedCount = max(0, toolCallsEmittedCount)
        self.ttftMilliseconds = max(0, ttftMilliseconds)
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.finishStatus = finishStatus
        self.cacheAnalytics = cacheAnalytics
        self.toolExecutionDurationMilliseconds = toolExecutionDurationMilliseconds.map { max(0, $0) }
        self.toolFailuresCount = toolFailuresCount.map { max(0, $0) }
        self.wasFailoverAttempt = wasFailoverAttempt
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(String.self, forKey: .schemaVersion) ?? AgentTelemetryTokens
            .schemaVersion
        self.id = try container.decode(UUID.self, forKey: .id)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.projectID = try container.decodeIfPresent(UUID.self, forKey: .projectID)
        self.projectName = try container.decode(String.self, forKey: .projectName)
        self.sessionID = try container.decode(UUID.self, forKey: .sessionID)
        self.turnID = try container.decode(UUID.self, forKey: .turnID)
        self.turnIndex = try max(1, container.decode(Int.self, forKey: .turnIndex))
        self.promptPreview = try AgentTelemetryTokens.makePromptPreview(container.decode(
            String.self,
            forKey: .promptPreview
        ))
        self.stepIndex = try max(1, container.decode(Int.self, forKey: .stepIndex))
        self.agentActor = try container.decode(AgentActorTag.self, forKey: .agentActor)
        self.engineeringMode = try container.decode(AgentEngineeringMode.self, forKey: .engineeringMode)
        self.moduleKind = try container.decode(AgentModelModuleKind.self, forKey: .moduleKind)
        self.providerKind = try container.decode(String.self, forKey: .providerKind)
        self.modelID = try container.decode(String.self, forKey: .modelID)
        self.modelDisplayName = try container.decode(String.self, forKey: .modelDisplayName)
        self.usage = try container.decode(LLMTokenUsage.self, forKey: .usage)
        self.systemPromptTokens = try max(0, container.decode(Int.self, forKey: .systemPromptTokens))
        self.declaredToolCount = try max(0, container.decode(Int.self, forKey: .declaredToolCount))
        self.toolCallsEmittedCount = try max(0, container.decode(Int.self, forKey: .toolCallsEmittedCount))
        self.ttftMilliseconds = try max(0, container.decode(Int.self, forKey: .ttftMilliseconds))
        self.durationMilliseconds = try max(0, container.decode(Int.self, forKey: .durationMilliseconds))
        self.finishStatus = try container.decode(AgentTelemetryStepFinishStatus.self, forKey: .finishStatus)
        self.cacheAnalytics = try container
            .decodeIfPresent(AgentStepCacheAnalytics.self, forKey: .cacheAnalytics) ?? .zero
        self.toolExecutionDurationMilliseconds = try container.decodeIfPresent(
            Int.self,
            forKey: .toolExecutionDurationMilliseconds
        )
        .map { max(0, $0) }
        self.toolFailuresCount = try container.decodeIfPresent(Int.self, forKey: .toolFailuresCount)
            .map { max(0, $0) }
        self.wasFailoverAttempt = try container.decodeIfPresent(Bool.self, forKey: .wasFailoverAttempt)
    }
}

/// Агрегированная сводка одного полного хода с вложенными шагами.
package struct AgentTelemetryTurnSummary: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let turnIndex: Int
    package let promptPreview: String
    package let agentActor: AgentActorTag
    package let engineeringMode: AgentEngineeringMode
    package let startedAt: Date
    package var completedAt: Date?
    package var isRunning: Bool
    package var steps: [AgentTelemetryStepRecord]

    package init(
        id: UUID,
        turnIndex: Int,
        promptPreview: String,
        agentActor: AgentActorTag,
        engineeringMode: AgentEngineeringMode,
        startedAt: Date = Date(),
        completedAt: Date? = nil,
        isRunning: Bool = false,
        steps: [AgentTelemetryStepRecord] = []
    ) {
        self.id = id
        self.turnIndex = max(1, turnIndex)
        self.promptPreview = AgentTelemetryTokens.makePromptPreview(promptPreview)
        self.agentActor = agentActor
        self.engineeringMode = engineeringMode
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.isRunning = isRunning
        self.steps = steps
    }

    package var aggregatedUsage: LLMTokenUsage {
        steps.reduce(.zero) { $0 + $1.usage }
    }

    package var totalDurationMilliseconds: Int {
        steps.reduce(0) { $0 + $1.durationMilliseconds }
    }

    package var totalToolCallsCount: Int {
        steps.reduce(0) { $0 + $1.toolCallsEmittedCount }
    }

    /// Суммарная локальная экономия токенов по всем шагам данного хода.
    package var totalLocallySavedTokens: Int {
        steps.reduce(0) { $0 + $1.cacheAnalytics.totalLocallySavedTokens }
    }
}

/// Полный кумулятивный снимок телеметрии конкретного агента в рамках выбранной сессии.
package struct AgentSessionTelemetrySnapshot: Codable, Sendable, Equatable, Hashable {
    package let sessionID: UUID
    package let agentActor: AgentActorTag
    package var turns: [AgentTelemetryTurnSummary]

    package init(
        sessionID: UUID,
        agentActor: AgentActorTag,
        turns: [AgentTelemetryTurnSummary] = []
    ) {
        self.sessionID = sessionID
        self.agentActor = agentActor
        self.turns = turns
    }

    package static func empty(sessionID: UUID = UUID(),
                              agentActor: AgentInstanceID = .defaultRoot) -> AgentSessionTelemetrySnapshot {
        AgentSessionTelemetrySnapshot(sessionID: sessionID, agentActor: agentActor, turns: [])
    }

    package var totalUsage: LLMTokenUsage {
        turns.reduce(.zero) { $0 + $1.aggregatedUsage }
    }

    package var totalDurationMilliseconds: Int {
        turns.reduce(0) { $0 + $1.totalDurationMilliseconds }
    }

    package var totalStepsCount: Int {
        turns.reduce(0) { $0 + $1.steps.count }
    }

    package var totalToolCallsCount: Int {
        turns.reduce(0) { $0 + $1.totalToolCallsCount }
    }

    /// Суммарная локальная экономия токенов за всю сессию агента.
    package var totalLocallySavedTokens: Int {
        turns.reduce(0) { $0 + $1.totalLocallySavedTokens }
    }

    package var isAnyTurnRunning: Bool {
        turns.contains(where: \.isRunning)
    }

    /// Детерминированно восстанавливает иерархию ходов и шагов из плоского списка записей JSONL.
    package static func rebuilding(
        sessionID: UUID,
        agentActor: AgentActorTag,
        from records: [AgentTelemetryStepRecord],
        activeRunningTurn: AgentTelemetryTurnSummary? = nil
    ) -> AgentSessionTelemetrySnapshot {
        let filtered = records.filter { $0.sessionID == sessionID && $0.agentActor == agentActor }
        var turnsByID: [UUID: AgentTelemetryTurnSummary] = [:]
        var orderedTurnIDs: [UUID] = []

        for record in filtered {
            if var existing = turnsByID[record.turnID] {
                existing.steps.append(record)
                existing.completedAt = record.timestamp
                turnsByID[record.turnID] = existing
            } else {
                orderedTurnIDs.append(record.turnID)
                turnsByID[record.turnID] = AgentTelemetryTurnSummary(
                    id: record.turnID,
                    turnIndex: record.turnIndex,
                    promptPreview: record.promptPreview,
                    agentActor: record.agentActor,
                    engineeringMode: record.engineeringMode,
                    startedAt: record.timestamp,
                    completedAt: record.timestamp,
                    isRunning: false,
                    steps: [record]
                )
            }
        }

        if let activeRunningTurn, activeRunningTurn.agentActor == agentActor {
            if var existing = turnsByID[activeRunningTurn.id] {
                existing.isRunning = activeRunningTurn.isRunning
                existing.completedAt = activeRunningTurn.isRunning ? nil : existing.completedAt
                turnsByID[activeRunningTurn.id] = existing
            } else {
                orderedTurnIDs.append(activeRunningTurn.id)
                turnsByID[activeRunningTurn.id] = activeRunningTurn
            }
        }

        let orderedTurns = orderedTurnIDs.compactMap { turnID -> AgentTelemetryTurnSummary? in
            guard var turn = turnsByID[turnID] else { return nil }
            turn.steps.sort { lhs, rhs in
                if lhs.stepIndex != rhs.stepIndex {
                    return lhs.stepIndex < rhs.stepIndex
                }
                return lhs.timestamp < rhs.timestamp
            }
            return turn
        }

        return AgentSessionTelemetrySnapshot(
            sessionID: sessionID,
            agentActor: agentActor,
            turns: orderedTurns
        )
    }
}

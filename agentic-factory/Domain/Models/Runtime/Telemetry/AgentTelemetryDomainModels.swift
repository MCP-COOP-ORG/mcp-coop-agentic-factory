//
//  AgentTelemetryDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/Telemetry
//  Чистые доменные модели телеметрии расхода токенов, аналитических записей JSONL (OpenTelemetry GenAI) и агрегатов хода/сессии (SDD AC-2..AC-6 / Clean Architecture / SRP / DRY / Sendable / Zero Magic)
//

import Foundation

// MARK: - Константы и форматтеры телеметрии (Zero Magic Strings & Numbers / 100% DRY)

nonisolated public enum AgentTelemetryTokens: Sendable {
    public static let schemaVersion = "1.0"
    public static let badgeSummary = "SUM"
    public static let badgeTurn = "TURN"

    public static let summaryTileIDSuffix = "_telemetry_summary"
    public static let turnTileIDPrefix = "telemetry_turn_"
    public static let stepTileIDPrefix = "telemetry_step_"

    public static let maxPromptPreviewCharacters = 72
    public static let ellipsisSuffix = "…"
    public static let singleSpace = " "
    public static let thousandThreshold = 1_000
    public static let millionThreshold = 1_000_000
    public static let millisecondsPerSecond = 1_000.0
    public static let subSecondThresholdMilliseconds = 1_000
    public static let decimalScaleFactor = 10.0
    public static let percentageScaleFactor = 100.0
    public static let maxPercentage = 100

    public static let millionsFormat = "%.1fM"
    public static let thousandsFormat = "%.1fK"
    public static let zeroSecondsLabel = "0s"
    public static let millisecondsSuffix = "ms"
    public static let secondsFormat = "%.1fs"
    public static let zeroTokensPerSecondLabel = "0 tok/s"
    public static let tokensPerSecondFormat = "%.1f tok/s"
    public static let percentSuffix = "%"
    public static let stepLogPrefix = " [In: "
    public static let stepLogCachedSeparator = ", Cached: "
    public static let stepLogOutputSeparator = ", Out: "
    public static let stepLogSuffix = "]"

    public static func summaryTileID(for agentActor: AgentActorTag) -> String {
        "\(agentActor.code)\(summaryTileIDSuffix)"
    }

    public static func turnTileID(for turnID: UUID) -> String {
        "\(turnTileIDPrefix)\(turnID.uuidString)"
    }

    public static func stepTileID(for stepID: UUID) -> String {
        "\(stepTileIDPrefix)\(stepID.uuidString)"
    }

    /// Нормализует однострочное превью пользовательского промпта для плашки хода `[TURN]`.
    public static func makePromptPreview(_ rawPrompt: String) -> String {
        let singleLine = rawPrompt
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: singleSpace)
        guard singleLine.count > maxPromptPreviewCharacters else {
            return singleLine
        }
        return String(singleLine.prefix(maxPromptPreviewCharacters)) + ellipsisSuffix
    }

    /// Компактное форматирование количества токенов для чипов (`420`, `1.4K`, `24K`, `1.2M`).
    public static func formatCompactTokens(_ count: Int) -> String {
        let safeCount = max(0, count)
        if safeCount >= millionThreshold {
            let millions = (Double(safeCount) / (Double(millionThreshold) / decimalScaleFactor)).rounded() / decimalScaleFactor
            return String(format: millionsFormat, millions)
        }
        if safeCount >= thousandThreshold {
            let thousands = (Double(safeCount) / (Double(thousandThreshold) / decimalScaleFactor)).rounded() / decimalScaleFactor
            return String(format: thousandsFormat, thousands)
        }
        return "\(safeCount)"
    }

    /// Форматирует чип кэшированных токенов с процентом попадания: `"10.8K (76%)"` или `"0 (0%)"`.
    public static func formatCachedTokens(cached: Int, totalInput: Int) -> String {
        let safeCached = max(0, cached)
        let safeTotal = max(0, totalInput)
        let hitPercent: Int
        if safeTotal > 0 {
            hitPercent = Int(((Double(safeCached) / Double(safeTotal)) * percentageScaleFactor).rounded())
        } else {
            hitPercent = 0
        }
        return "\(formatCompactTokens(safeCached)) (\(min(maxPercentage, max(0, hitPercent)))\(percentSuffix))"
    }

    /// Форматирует длительность в миллисекундах в человекочитаемый вид (`"420ms"`, `"1.8s"`, `"12.4s"`).
    public static func formatDuration(milliseconds: Int) -> String {
        let safeMs = max(0, milliseconds)
        if safeMs == 0 {
            return zeroSecondsLabel
        }
        if safeMs < subSecondThresholdMilliseconds {
            return "\(safeMs)\(millisecondsSuffix)"
        }
        let seconds = Double(safeMs) / millisecondsPerSecond
        return String(format: secondsFormat, seconds)
    }

    /// Вычисляет и форматирует скорость генерации (`"48.2 tok/s"`).
    public static func formatTokensPerSecond(outputTokens: Int, durationMilliseconds: Int) -> String {
        guard outputTokens > 0, durationMilliseconds > 0 else {
            return zeroTokensPerSecondLabel
        }
        let seconds = Double(durationMilliseconds) / millisecondsPerSecond
        guard seconds > 0 else { return zeroTokensPerSecondLabel }
        let rate = Double(outputTokens) / seconds
        return String(format: tokensPerSecondFormat, rate)
    }

    /// Формирует компактный суффикс телеметрии для строки лога завершённого шага LLM (`" [In: 1.2K, Cached: 900 (75%), Out: 350]"`).
    public static func formatStepLogSummary(usage: LLMTokenUsage) -> String {
        let inFormatted = formatCompactTokens(usage.inputTokens)
        let cachedFormatted = formatCachedTokens(cached: usage.cacheReadInputTokens, totalInput: usage.inputTokens)
        let outFormatted = formatCompactTokens(usage.outputTokens)
        return "\(stepLogPrefix)\(inFormatted)\(stepLogCachedSeparator)\(cachedFormatted)\(stepLogOutputSeparator)\(outFormatted)\(stepLogSuffix)"
    }
}

// MARK: - Статус завершения шага LLM (Finish Status)

nonisolated public enum AgentTelemetryStepFinishStatus: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case completed = "completed"
    case toolCalls = "tool_calls"
    case failed = "failed"
    case cancelled = "cancelled"
}

// MARK: - Атомарная запись шага телеметрии LLM (AgentTelemetryStepRecord — AC-4, AC-5)

/// Плоская каноническая запись одного вызова LLM для сериализации в `telemetry-<agentCode>.jsonl` и `token-ledger.jsonl`.
/// Использует `snake_case` ключи, совместимые с аналитическими запросами `DuckDB` / `Polars` и конвенциями OpenTelemetry GenAI.
nonisolated public struct AgentTelemetryStepRecord: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let schemaVersion: String
    public let id: UUID
    public let timestamp: Date
    public let projectID: UUID?
    public let projectName: String
    public let sessionID: UUID
    public let turnID: UUID
    public let turnIndex: Int
    public let promptPreview: String
    public let stepIndex: Int
    public let agentActor: AgentActorTag
    public let engineeringMode: AgentEngineeringMode
    public let moduleKind: AgentModelModuleKind
    public let providerKind: String
    public let modelID: String
    public let modelDisplayName: String
    public let usage: LLMTokenUsage
    public let systemPromptTokens: Int
    public let declaredToolCount: Int
    public let toolCallsEmittedCount: Int
    public let ttftMilliseconds: Int
    public let durationMilliseconds: Int
    public let finishStatus: AgentTelemetryStepFinishStatus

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
    }

    public init(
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
        finishStatus: AgentTelemetryStepFinishStatus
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
    }
}

// MARK: - Сводка одного пользовательского хода (AgentTelemetryTurnSummary — Уровень 1 `[TURN]`)

/// Агрегированная сводка одного полного хода (от промпта пользователя до завершения ответа агента) с вложенными шагами `[THK]/[DEC]/[EXC]`.
nonisolated public struct AgentTelemetryTurnSummary: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let turnIndex: Int
    public let promptPreview: String
    public let agentActor: AgentActorTag
    public let engineeringMode: AgentEngineeringMode
    public let startedAt: Date
    public var completedAt: Date?
    public var isRunning: Bool
    public var steps: [AgentTelemetryStepRecord]

    public init(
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

    public var aggregatedUsage: LLMTokenUsage {
        steps.reduce(.zero) { $0 + $1.usage }
    }

    public var totalDurationMilliseconds: Int {
        steps.reduce(0) { $0 + $1.durationMilliseconds }
    }

    public var totalToolCallsCount: Int {
        steps.reduce(0) { $0 + $1.toolCallsEmittedCount }
    }
}

// MARK: - Кумулятивный снимок телеметрии сессии агента (AgentSessionTelemetrySnapshot — Уровень 0 `[SUM]`)

/// Полный снимок телеметрии конкретного агента в рамках выбранного чата (сессии).
nonisolated public struct AgentSessionTelemetrySnapshot: Codable, Sendable, Equatable, Hashable {
    public let sessionID: UUID
    public let agentActor: AgentActorTag
    public var turns: [AgentTelemetryTurnSummary]

    public init(
        sessionID: UUID,
        agentActor: AgentActorTag,
        turns: [AgentTelemetryTurnSummary] = []
    ) {
        self.sessionID = sessionID
        self.agentActor = agentActor
        self.turns = turns
    }

    public static func empty(sessionID: UUID = UUID(), agentActor: AgentActorTag = .mainAgent) -> AgentSessionTelemetrySnapshot {
        AgentSessionTelemetrySnapshot(sessionID: sessionID, agentActor: agentActor, turns: [])
    }

    public var totalUsage: LLMTokenUsage {
        turns.reduce(.zero) { $0 + $1.aggregatedUsage }
    }

    public var totalDurationMilliseconds: Int {
        turns.reduce(0) { $0 + $1.totalDurationMilliseconds }
    }

    public var totalStepsCount: Int {
        turns.reduce(0) { $0 + $1.steps.count }
    }

    public var totalToolCallsCount: Int {
        turns.reduce(0) { $0 + $1.totalToolCallsCount }
    }

    public var isAnyTurnRunning: Bool {
        turns.contains(where: \.isRunning)
    }

    /// Детерминированно собирает иерархию ходов `[TURN]` и шагов `[THK]/[DEC]/[EXC]` из плоского списка записей `JSONL` (`AC-3`, `AC-6`).
    public static func rebuilding(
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

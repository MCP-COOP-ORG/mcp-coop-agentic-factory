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

// MARK: - Константы и модели 5-контурной системы кеширования (SDD con-runtime-agent-caching / Zero Magic)

nonisolated public enum AgentCacheTokens: Sendable {
    /// Стандартное 5-минутное окно жизни горячего серверного префиксного KV-кеша (`300` секунд).
    public static let hotCacheTTLSeconds: TimeInterval = 300.0
    /// Порог оценки входных токенов ветки (`80%` от рабочего окна `120K`), при превышении которого запускается Контур #5 даже на горячем кеше.
    public static let compactionTokenThreshold = 96_000
    /// Количество последних сообщений диалога, которые никогда не затрагиваются маскированием Контура #5.
    public static let protectedRecentMessagesCount = 6
    /// Минимальная длина `tool_result` в символах (`~300` токенов), начиная с которой старое наблюдение подлежит маскированию в Контуре #5.
    public static let minMaskingContentCharacters = 1_200
    /// Длина полного шестнадцатеричного `SHA-256` дайджеста (`64` символа).
    public static let sha256HexLength = 64
    /// Длина короткого `SHA-256` дайджеста в паспортах дедупликации и компакции.
    public static let shortHashPrefixLength = 12
    /// Количество начальных строк вывода команды в превью Контура #5.
    public static let previewHeadLinesCount = 3
    /// Количество финальных строк вывода команды в превью Контура #5.
    public static let previewTailLinesCount = 5
    /// Глубина выборки `query_context` по умолчанию для ключа дедупликации Контура #4.
    public static let defaultQueryDepth = 1
    /// Флаг включения AST по умолчанию для ключа дедупликации Контура #4.
    public static let defaultIncludeAST = true

    // Wire-ключи и разделители Контуров #1, #4, #5
    public static let cacheControlKey = "cache_control"
    public static let cacheControlTypeKey = "type"
    public static let cacheControlEphemeralValue = "ephemeral"
    public static let promptCacheKeyField = "prompt_cache_key"
    public static let textBlockTypeValue = "text"
    public static let textBlockKey = "text"
    public static let keySeparator = ":"
    public static let hashFragmentSeparator = "#"
    public static let rangeDashSeparator = "-"
    public static let slashPrefix = "/"
    public static let dotSlashPrefix = "./"
    public static let untrackedDigestPrefix = "untracked:"
    public static let fallbackGenericToolName = "tool"
    public static let openRouterAnthropicPrefix = "anthropic/"
    public static let openRouterClaudeSubstring = "claude"
    public static let openRouterGooglePrefix = "google/"
    public static let openRouterGeminiSubstring = "gemini"

    // Теги и шаблоны Контуров #1, #4, #5
    public static let contextGraphDeltaOpenTag = "<context_graph_delta>"
    public static let contextGraphDeltaCloseTag = "</context_graph_delta>"
    public static let readCacheStubPrefix = "[Cached unchanged (sha256: "
    public static let readCacheStubMiddle = ") — identical content already in context from step #"
    public static let readCacheStubSuffix = "]"
    public static let compactedPrefix = "[Compacted "
    public static let compactedSuffix = "]"

    /// Формирует детерминированную заглушку Контура #4 при совпадении `SHA-256` с более ранним шагом.
    public static func makeReadCacheStub(shortHash: String, stepIndex: Int) -> String {
        "\(readCacheStubPrefix)\(shortHash)\(readCacheStubMiddle)\(stepIndex)\(readCacheStubSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного чтения файла.
    public static func makeCompactedReadFilePassport(path: String, shortHash: String, lineCount: Int) -> String {
        "\(compactedPrefix)read_file: \(path) (sha256: \(shortHash), \(lineCount) lines) — call read_file again if exact code is needed\(compactedSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного вывода терминальной команды.
    public static func makeCompactedCommandPassport(lineCount: Int, headPreview: String, tailPreview: String) -> String {
        "\(compactedPrefix)run_command output (\(lineCount) lines) — head/tail preview:\n\(headPreview)\n...\n\(tailPreview)\(compactedSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного результата инструмента (`query_context`, `search_codebase` и др.).
    public static func makeCompactedGenericToolPassport(toolName: String, originalTokens: Int) -> String {
        "\(compactedPrefix)\(toolName) result (\(originalTokens) tok) — re-query if needed\(compactedSuffix)"
    }

    /// Форматирует строку добавленного узла для `<context_graph_delta>`.
    public static func formatDeltaAddedNode(id: String, updatedAt: String, tokens: Int) -> String {
        "+ Added node: \(id) (updated: \(updatedAt), \(tokens) tok)"
    }

    /// Форматирует строку изменённого узла для `<context_graph_delta>`.
    public static func formatDeltaModifiedNode(id: String, updatedAt: String, tokens: Int) -> String {
        "~ Modified node: \(id) (updated: \(updatedAt), \(tokens) tok)"
    }

    /// Форматирует строку удалённого узла для `<context_graph_delta>`.
    public static func formatDeltaRemovedNode(id: String) -> String {
        "- Removed node: \(id)"
    }

    /// Форматирует строку нового неиндексированного файла Swift для `<context_graph_delta>`.
    public static func formatDeltaAddedUntrackedFile(path: String) -> String {
        "+ Untracked Swift file: \(path)"
    }

    /// Форматирует строку проиндексированного или удалённого файла Swift для `<context_graph_delta>`.
    public static func formatDeltaRemovedUntrackedFile(path: String) -> String {
        "- Indexed/Removed Swift file: \(path)"
    }

    /// Форматирует резервную строку дайджеста графа контекста для `<context_graph_delta>`.
    public static func formatDeltaFallbackDigest(shortDigest: String) -> String {
        "Context graph updated (digest: \(shortDigest))"
    }

    /// Оборачивает компактную дельту графа `.context/` для добавления в хвост сообщения при замороженном `systemPrompt` (`AC-2`).
    public static func makeContextGraphDeltaBlock(summaryLines: [String]) -> String {
        let body = summaryLines.joined(separator: "\n")
        return "\(contextGraphDeltaOpenTag)\n\(body)\n\(contextGraphDeltaCloseTag)"
    }
}

/// Единый канонический ключ изоляции кеша когнитивной ветки по сессии, роли агента и когнитивному модулю (`SDD con-runtime-agent-caching AC-1..AC-5 / 100% DRY`).
nonisolated public struct AgentBranchCacheKey: Hashable, Sendable, Codable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let moduleKind: AgentModelModuleKind

    public init(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.moduleKind = moduleKind
    }
}

/// Состояние температурного окна серверного префиксного кеша Контура #1 (`AC-2`).
nonisolated public enum AgentCacheWindowState: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case hot = "hot"
    case coldExpired = "cold_expired"
}

/// Причина сброса или обновления серверного префиксного кеша Контура #1 (`AC-2`, `AC-6`).
nonisolated public enum AgentCacheBustReason: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case none = "none"
    case coldStart = "cold_start"
    case ttlExpired = "ttl_expired"
    case systemPromptRefreshed = "system_prompt_refreshed"
    case toolsChanged = "tools_changed"
    case compactionApplied = "compaction_applied"
    case modelFallback = "model_fallback"
}

/// Полная 5-контурная аналитика кеширования одного шага LLM для записи в `JSONL` и расчёта сводной локальной экономии (`SDD con-runtime-agent-caching AC-1..AC-6`).
nonisolated public struct AgentStepCacheAnalytics: Codable, Sendable, Equatable, Hashable {
    /// Контур #1: состояние 5-минутного окна серверного кеша (`hot` / `cold_expired`).
    public let windowState: AgentCacheWindowState
    /// Контур #1: причина инвалидации префикса на данном шаге (`none`, если префикс сохранён).
    public let cacheBustReason: AgentCacheBustReason
    /// Контур #1: короткий `SHA-256` дайджест канонического префикса (`systemPrompt + sorted tools`).
    public let prefixHash: String
    /// Контур #1: флаг заморозки `systemPrompt` в рамках 5-минутного горячего окна.
    public let isSystemPromptPinned: Bool
    /// Контур #2: количество токенов соседних когнитивных веток (`[THK]/[DEC]/[EXC]`), отсечённых изоляцией ветки.
    public let branchIsolatedSavedTokens: Int
    /// Контур #3: количество токенов `.context/` и `MCP`-схем, сэкономленных за счёт Progressive Disclosure.
    public let progressiveDisclosureSavedTokens: Int
    /// Контур #4: количество срабатываний детерминированного `SHA-256` Read Cache (`read_file` / `query_context`) на этом шаге.
    public let readCacheHitsCount: Int
    /// Контур #4: количество токенов, сэкономленных за счёт замены дублирующихся чтений на `SHA-256` заглушку.
    public let readCacheSavedTokens: Int
    /// Контур #5: применялось ли маскирование старых наблюдений (`Observation Masking`) перед отправкой этого шага.
    public let compactionApplied: Bool
    /// Контур #5: количество замаскированных сообщений `tool_result` на этом шаге.
    public let compactedMessagesCount: Int
    /// Контур #5: количество токенов, сэкономленных за счёт маскирования старых `tool_result`.
    public let compactionSavedTokens: Int

    private enum CodingKeys: String, CodingKey {
        case windowState = "window_state"
        case cacheBustReason = "cache_bust_reason"
        case prefixHash = "prefix_hash"
        case isSystemPromptPinned = "is_system_prompt_pinned"
        case branchIsolatedSavedTokens = "branch_isolated_saved_tokens"
        case progressiveDisclosureSavedTokens = "progressive_disclosure_saved_tokens"
        case readCacheHitsCount = "read_cache_hits_count"
        case readCacheSavedTokens = "read_cache_saved_tokens"
        case compactionApplied = "compaction_applied"
        case compactedMessagesCount = "compacted_messages_count"
        case compactionSavedTokens = "compaction_saved_tokens"
    }

    public init(
        windowState: AgentCacheWindowState = .coldExpired,
        cacheBustReason: AgentCacheBustReason = .none,
        prefixHash: String = "",
        isSystemPromptPinned: Bool = false,
        branchIsolatedSavedTokens: Int = 0,
        progressiveDisclosureSavedTokens: Int = 0,
        readCacheHitsCount: Int = 0,
        readCacheSavedTokens: Int = 0,
        compactionApplied: Bool = false,
        compactedMessagesCount: Int = 0,
        compactionSavedTokens: Int = 0
    ) {
        self.windowState = windowState
        self.cacheBustReason = cacheBustReason
        self.prefixHash = prefixHash
        self.isSystemPromptPinned = isSystemPromptPinned
        self.branchIsolatedSavedTokens = max(0, branchIsolatedSavedTokens)
        self.progressiveDisclosureSavedTokens = max(0, progressiveDisclosureSavedTokens)
        self.readCacheHitsCount = max(0, readCacheHitsCount)
        self.readCacheSavedTokens = max(0, readCacheSavedTokens)
        self.compactionApplied = compactionApplied
        self.compactedMessagesCount = max(0, compactedMessagesCount)
        self.compactionSavedTokens = max(0, compactionSavedTokens)
    }

    /// Суммарное количество токенов, сэкономленных локальными контурами рантайма (`Контуры #2 + #3 + #4 + #5`), для вывода одной строкой в паспорте `i` (`AC-6`).
    public var totalLocallySavedTokens: Int {
        branchIsolatedSavedTokens
            + progressiveDisclosureSavedTokens
            + readCacheSavedTokens
            + compactionSavedTokens
    }

    public static let zero = AgentStepCacheAnalytics()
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
    public let cacheAnalytics: AgentStepCacheAnalytics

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
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheAnalytics: AgentStepCacheAnalytics = .zero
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
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(String.self, forKey: .schemaVersion) ?? AgentTelemetryTokens.schemaVersion
        self.id = try container.decode(UUID.self, forKey: .id)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.projectID = try container.decodeIfPresent(UUID.self, forKey: .projectID)
        self.projectName = try container.decode(String.self, forKey: .projectName)
        self.sessionID = try container.decode(UUID.self, forKey: .sessionID)
        self.turnID = try container.decode(UUID.self, forKey: .turnID)
        self.turnIndex = max(1, try container.decode(Int.self, forKey: .turnIndex))
        self.promptPreview = AgentTelemetryTokens.makePromptPreview(try container.decode(String.self, forKey: .promptPreview))
        self.stepIndex = max(1, try container.decode(Int.self, forKey: .stepIndex))
        self.agentActor = try container.decode(AgentActorTag.self, forKey: .agentActor)
        self.engineeringMode = try container.decode(AgentEngineeringMode.self, forKey: .engineeringMode)
        self.moduleKind = try container.decode(AgentModelModuleKind.self, forKey: .moduleKind)
        self.providerKind = try container.decode(String.self, forKey: .providerKind)
        self.modelID = try container.decode(String.self, forKey: .modelID)
        self.modelDisplayName = try container.decode(String.self, forKey: .modelDisplayName)
        self.usage = try container.decode(LLMTokenUsage.self, forKey: .usage)
        self.systemPromptTokens = max(0, try container.decode(Int.self, forKey: .systemPromptTokens))
        self.declaredToolCount = max(0, try container.decode(Int.self, forKey: .declaredToolCount))
        self.toolCallsEmittedCount = max(0, try container.decode(Int.self, forKey: .toolCallsEmittedCount))
        self.ttftMilliseconds = max(0, try container.decode(Int.self, forKey: .ttftMilliseconds))
        self.durationMilliseconds = max(0, try container.decode(Int.self, forKey: .durationMilliseconds))
        self.finishStatus = try container.decode(AgentTelemetryStepFinishStatus.self, forKey: .finishStatus)
        self.cacheAnalytics = try container.decodeIfPresent(AgentStepCacheAnalytics.self, forKey: .cacheAnalytics) ?? .zero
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

    /// Суммарная локальная экономия токенов (Контуры #2–#5) по всем шагам данного хода (`AC-6`).
    public var totalLocallySavedTokens: Int {
        steps.reduce(0) { $0 + $1.cacheAnalytics.totalLocallySavedTokens }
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

    /// Суммарная локальная экономия токенов (Контуры #2–#5) за всю сессию агента (`AC-6`).
    public var totalLocallySavedTokens: Int {
        turns.reduce(0) { $0 + $1.totalLocallySavedTokens }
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

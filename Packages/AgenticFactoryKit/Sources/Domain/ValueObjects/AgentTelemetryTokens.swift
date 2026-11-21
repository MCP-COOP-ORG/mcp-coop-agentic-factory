// ABOUTME: Domain/ValueObjects/AgentTelemetryTokens.swift
// ROLE: Синтаксические токены, детерминированные шаблоны дельт и форматирование телеметрии токенов.
// BOUNDARIES: Запрещены сервисные накопители телеметрии и зависимости от UI.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation
import CommonFoundation

/// Константы и форматтеры телеметрии расхода токенов.
package enum AgentTelemetryTokens: Sendable {
    package static let schemaVersion = "1.0"
    package static let badgeSummary = "SUM"
    package static let badgeTurn = "TURN"

    package static let summaryTileIDSuffix = "_telemetry_summary"
    package static let turnTileIDPrefix = "telemetry_turn_"
    package static let stepTileIDPrefix = "telemetry_step_"

    package static let maxPromptPreviewCharacters = 72
    package static let ellipsisSuffix = "…"
    package static let singleSpace = " "
    package static let stepLogPrefix = " [In: "
    package static let stepLogCachedSeparator = ", Cached: "
    package static let stepLogOutputSeparator = ", Out: "
    package static let stepLogSuffix = "]"

    package static func summaryTileID(for agentActor: AgentActorTag) -> String {
        "\(agentActor.code)\(summaryTileIDSuffix)"
    }

    package static func turnTileID(for turnID: UUID) -> String {
        "\(turnTileIDPrefix)\(turnID.uuidString)"
    }

    package static func stepTileID(for stepID: UUID) -> String {
        "\(stepTileIDPrefix)\(stepID.uuidString)"
    }

    /// Нормализует однострочное превью пользовательского промпта для плашки хода [TURN].
    package static func makePromptPreview(_ rawPrompt: String) -> String {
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

    /// Компактное форматирование количества токенов для чипов (делегирует в CommonFoundation).
    package static func formatCompactTokens(_ count: Int) -> String {
        MetricFormatters.formatCompactTokens(count)
    }

    /// Форматирует чип кэшированных токенов с процентом попадания.
    package static func formatCachedTokens(cached: Int, totalInput: Int) -> String {
        MetricFormatters.formatCachedTokens(cached: cached, totalInput: totalInput)
    }

    /// Форматирует длительность в миллисекундах в человекочитаемый вид.
    package static func formatDuration(milliseconds: Int) -> String {
        MetricFormatters.formatDuration(milliseconds: milliseconds)
    }

    /// Вычисляет и форматирует скорость генерации токенов.
    package static func formatTokensPerSecond(outputTokens: Int, durationMilliseconds: Int) -> String {
        MetricFormatters.formatTokensPerSecond(outputTokens: outputTokens, durationMilliseconds: durationMilliseconds)
    }

    /// Формирует компактный суффикс телеметрии для строки лога завершённого шага LLM.
    package static func formatStepLogSummary(usage: LLMTokenUsage) -> String {
        let inFormatted = formatCompactTokens(usage.inputTokens)
        let cachedFormatted = formatCachedTokens(cached: usage.cacheReadInputTokens, totalInput: usage.inputTokens)
        let outFormatted = formatCompactTokens(usage.outputTokens)
        return "\(stepLogPrefix)\(inFormatted)\(stepLogCachedSeparator)\(cachedFormatted)\(stepLogOutputSeparator)\(outFormatted)\(stepLogSuffix)"
    }
}

/// Константы и шаблоны 5-контурной системы кэширования.
package enum AgentCacheTokens: Sendable {
    package static let hotCacheTTLSeconds: TimeInterval = 300.0
    package static let compactionTokenThreshold = 96000
    package static let protectedRecentMessagesCount = 6
    package static let minMaskingContentCharacters = 1200
    package static let sha256HexLength = 64
    package static let shortHashPrefixLength = 12
    package static let previewHeadLinesCount = 3
    package static let previewTailLinesCount = 5
    package static let defaultQueryDepth = 1
    package static let defaultIncludeAST = true

    package static let cacheControlKey = "cache_control"
    package static let cacheControlTypeKey = "type"
    package static let cacheControlEphemeralValue = "ephemeral"
    package static let promptCacheKeyField = "prompt_cache_key"
    package static let textBlockTypeValue = "text"
    package static let textBlockKey = "text"
    package static let keySeparator = ":"
    package static let hashFragmentSeparator = "#"
    package static let rangeDashSeparator = "-"
    package static let slashPrefix = "/"
    package static let dotSlashPrefix = "./"
    package static let untrackedDigestPrefix = "untracked:"
    package static let fallbackGenericToolName = "tool"
    package static let openRouterAnthropicPrefix = "anthropic/"
    package static let openRouterClaudeSubstring = "claude"
    package static let openRouterGooglePrefix = "google/"
    package static let openRouterGeminiSubstring = "gemini"

    package static let contextGraphDeltaOpenTag = "<context_graph_delta>"
    package static let contextGraphDeltaCloseTag = "</context_graph_delta>"
    package static let readCacheStubPrefix = "[Cached unchanged (sha256: "
    package static let readCacheStubMiddle = ") — identical content already in context from step #"
    package static let readCacheStubSuffix = "]"
    package static let compactedPrefix = "[Compacted "
    package static let compactedSuffix = "]"

    /// Формирует детерминированную заглушку Контура #4 при совпадении SHA-256.
    package static func makeReadCacheStub(shortHash: String, stepIndex: Int) -> String {
        "\(readCacheStubPrefix)\(shortHash)\(readCacheStubMiddle)\(stepIndex)\(readCacheStubSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного чтения файла.
    package static func makeCompactedReadFilePassport(path: String, shortHash: String, lineCount: Int) -> String {
        "\(compactedPrefix)read_file: \(path) (sha256: \(shortHash), \(lineCount) lines) — call read_file again if exact code is needed\(compactedSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного вывода команды.
    package static func makeCompactedCommandPassport(lineCount: Int, headPreview: String,
                                                     tailPreview: String) -> String {
        "\(compactedPrefix)run_command output (\(lineCount) lines) — head/tail preview:\n\(headPreview)\n...\n\(tailPreview)\(compactedSuffix)"
    }

    /// Формирует детерминированный паспорт Контура #5 для замаскированного результата инструмента.
    package static func makeCompactedGenericToolPassport(toolName: String, originalTokens: Int) -> String {
        "\(compactedPrefix)\(toolName) result (\(originalTokens) tok) — re-query if needed\(compactedSuffix)"
    }

    /// Форматирует строку добавленного узла для <context_graph_delta>.
    package static func formatDeltaAddedNode(id: String, updatedAt: String, tokens: Int) -> String {
        "+ Added node: \(id) (updated: \(updatedAt), \(tokens) tok)"
    }

    /// Форматирует строку изменённого узла для <context_graph_delta>.
    package static func formatDeltaModifiedNode(id: String, updatedAt: String, tokens: Int) -> String {
        "~ Modified node: \(id) (updated: \(updatedAt), \(tokens) tok)"
    }

    /// Форматирует строку удалённого узла для <context_graph_delta>.
    package static func formatDeltaRemovedNode(id: String) -> String {
        "- Removed node: \(id)"
    }

    /// Форматирует строку нового неиндексированного файла Swift для <context_graph_delta>.
    package static func formatDeltaAddedUntrackedFile(path: String) -> String {
        "+ Untracked Swift file: \(path)"
    }

    /// Форматирует строку проиндексированного или удалённого файла Swift для <context_graph_delta>.
    package static func formatDeltaRemovedUntrackedFile(path: String) -> String {
        "- Indexed/Removed Swift file: \(path)"
    }

    /// Форматирует резервную строку дайджеста графа контекста для <context_graph_delta>.
    package static func formatDeltaFallbackDigest(shortDigest: String) -> String {
        "Context graph updated (digest: \(shortDigest))"
    }

    /// Оборачивает компактную дельту графа .context/ для добавления в хвост сообщения.
    package static func makeContextGraphDeltaBlock(summaryLines: [String]) -> String {
        let body = summaryLines.joined(separator: "\n")
        return "\(contextGraphDeltaOpenTag)\n\(body)\n\(contextGraphDeltaCloseTag)"
    }
}

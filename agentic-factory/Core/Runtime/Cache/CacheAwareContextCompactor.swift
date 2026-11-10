//
//  CacheAwareContextCompactor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Cache
//  Компаратор и маскировщик контекста Контура #5: Deterministic Observation Masking старых наблюдений при остывшем кеше или превышении порога токенов (SDD AC-5 / con-runtime-agent-caching / Swift 6 Strict Concurrency / Zero Magic / 100% DRY)
//

import Foundation

// MARK: - Результат компакции контекста (Zero Magic / Sendable / Equatable)

/// Результат применения детерминированного маскирования контекста Контура #5 (`AC-5`).
nonisolated public struct ContextCompactionResult: Sendable, Equatable {
    /// Результирующий список сообщений диалога с замаскированными паспортами старых `tool_result`.
    public let messages: [LLMChatMessage]
    /// Флаг, было ли применено хотя бы одно маскирование на данном проходе.
    public let compactionApplied: Bool
    /// Количество замаскированных сообщений `tool_result`.
    public let compactedMessagesCount: Int
    /// Суммарное количество сэкономленных токенов.
    public let savedTokens: Int

    public init(
        messages: [LLMChatMessage],
        compactionApplied: Bool,
        compactedMessagesCount: Int,
        savedTokens: Int
    ) {
        self.messages = messages
        self.compactionApplied = compactionApplied
        self.compactedMessagesCount = compactedMessagesCount
        self.savedTokens = savedTokens
    }
}

// MARK: - Маскировщик контекста (Контур #5)

/// Чистый компонент детерминированного маскирования контекста Контура #5 (`SDD AC-5`).
///
/// **Why & How:**
/// В длительных сессиях объёмные выводы инструментов (`read_file`, `run_command`, `query_context`) раздувают окно контекста.
/// Однако произвольная обрезка или обобщение истории нарушают KV-кеш сервера LLM и могут вызвать галлюцинации.
///
/// Контур #5 решает это строго детерминированно:
/// 1. **Безопасный триггер:** Запускается только тогда, когда серверный префиксный кеш уже остыл (`windowState == .coldExpired`
///    или `shouldRunColdCacheCompaction == true`), либо когда суммарный объём токенов ветки превышает порог безопасности
///    `AgentCacheTokens.compactionTokenThreshold` (`96,000` токенов — 80% от окна 120K).
/// 2. **Защита недавней истории:** Последние `AgentCacheTokens.protectedRecentMessagesCount` (`6`) сообщений остаются
///    на 100% нетронутыми, обеспечивая агенту непосредственную рабочую память.
/// 3. **Целостность протокола:** Маскируются исключительно старые `tool_result` (`msg.toolCallID != nil`),
///    а системные промпты, пользовательские сообщения, планы и рассуждения ассистента, а также структура `tool_use <-> tool_result`
///    сохраняются в неизменном виде.
/// 4. **Компактные паспорта:** Старый вывод заменяется на детерминированный паспорт с контрольным хешем и метаданными,
///    позволяя агенту при необходимости перечитать файл заново.
nonisolated public struct CacheAwareContextCompactor: Sendable {

    /// Оценивает суммарное число входных токенов системного промпта и истории сообщений (`100% DRY`).
    public static func estimateConversationTokens(
        systemPrompt: String?,
        messages: [LLMChatMessage]
    ) -> Int {
        var total = 0
        if let systemPrompt, !systemPrompt.isEmpty {
            total += HarnessRuleParser.estimateTokens(for: systemPrompt)
        }
        for msg in messages {
            total += HarnessRuleParser.estimateTokens(for: msg.content)
        }
        return total
    }

    /// Выполняет детерминированное маскирование старых наблюдений при соблюдении температурных или емкостных условий.
    public static func compactIfNeeded(
        messages: [LLMChatMessage],
        systemPrompt: String?,
        windowState: AgentCacheWindowState,
        shouldRunColdCacheCompaction: Bool,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited
    ) -> ContextCompactionResult {
        let effectiveTokenThreshold = rateLimitMode.isRateLimited
            ? AgentCacheTokens.rateLimitedCompactionTokenThreshold
            : AgentCacheTokens.compactionTokenThreshold
        let protectedCount = rateLimitMode.isRateLimited
            ? AgentCacheTokens.rateLimitedProtectedRecentMessagesCount
            : AgentCacheTokens.protectedRecentMessagesCount
        let minMaskingChars = rateLimitMode.isRateLimited
            ? AgentCacheTokens.rateLimitedMinMaskingContentCharacters
            : AgentCacheTokens.minMaskingContentCharacters

        let estimatedInputTokens = estimateConversationTokens(
            systemPrompt: systemPrompt,
            messages: messages
        )

        let isTriggered = shouldRunColdCacheCompaction
            || (windowState == .coldExpired && messages.count > protectedCount)
            || estimatedInputTokens >= effectiveTokenThreshold

        guard isTriggered, messages.count > protectedCount else {
            return ContextCompactionResult(
                messages: messages,
                compactionApplied: false,
                compactedMessagesCount: 0,
                savedTokens: 0
            )
        }

        let candidateRange = 0 ..< (messages.count - protectedCount)
        var updatedMessages = messages
        var totalSavedTokens = 0
        var compactedCount = 0

        for index in candidateRange {
            let msg = updatedMessages[index]

            guard msg.toolCallID != nil,
                  !msg.isToolError,
                  msg.content.count >= minMaskingChars,
                  !msg.content.hasPrefix(AgentCacheTokens.compactedPrefix),
                  !msg.content.hasPrefix(AgentCacheTokens.readCacheStubPrefix)
            else {
                continue
            }

            let originalTokens = HarnessRuleParser.estimateTokens(for: msg.content)
            let resolvedToolName = resolveToolName(for: msg, in: messages)
            let passport: String

            if resolvedToolName == AgentToolTokens.readFileToolName {
                let path = extractPath(for: msg.toolCallID, in: messages) ?? AgentToolTokens.readFileToolName
                let shortHash = LLMPromptCacheWirePolicy.shortSHA256Hex(msg.content)
                let lineCount = msg.content.components(separatedBy: .newlines).count
                passport = AgentCacheTokens.makeCompactedReadFilePassport(path: path, shortHash: shortHash, lineCount: lineCount)
            } else if resolvedToolName == AgentToolTokens.runCommandToolName {
                let lines = msg.content.components(separatedBy: .newlines)
                let headLines = lines.prefix(AgentCacheTokens.previewHeadLinesCount).joined(separator: CognitiveNodeChainExecutor.newlineString)
                let tailLines = lines.suffix(AgentCacheTokens.previewTailLinesCount).joined(separator: CognitiveNodeChainExecutor.newlineString)
                passport = AgentCacheTokens.makeCompactedCommandPassport(lineCount: lines.count, headPreview: headLines, tailPreview: tailLines)
            } else {
                let toolName = resolvedToolName ?? AgentCacheTokens.fallbackGenericToolName
                passport = AgentCacheTokens.makeCompactedGenericToolPassport(toolName: toolName, originalTokens: originalTokens)
            }

            let compactedTokens = HarnessRuleParser.estimateTokens(for: passport)
            let saved = max(0, originalTokens - compactedTokens)

            updatedMessages[index] = msg.replacingContent(passport)
            totalSavedTokens += saved
            compactedCount += 1
        }

        guard compactedCount > 0 else {
            return ContextCompactionResult(
                messages: messages,
                compactionApplied: false,
                compactedMessagesCount: 0,
                savedTokens: 0
            )
        }

        return ContextCompactionResult(
            messages: updatedMessages,
            compactionApplied: true,
            compactedMessagesCount: compactedCount,
            savedTokens: totalSavedTokens
        )
    }

    // MARK: - Вспомогательное детерминированное извлечение метаданных инструментов (DRY)

    private static func resolveToolName(for msg: LLMChatMessage, in messages: [LLMChatMessage]) -> String? {
        if let name = msg.toolName, !name.isEmpty {
            return name
        }
        guard let toolCallID = msg.toolCallID else { return nil }
        for priorMsg in messages {
            for call in priorMsg.toolCalls where call.id == toolCallID {
                return call.toolName
            }
        }
        return nil
    }

    private static func extractPath(for toolCallID: String?, in messages: [LLMChatMessage]) -> String? {
        guard let toolCallID else { return nil }
        for priorMsg in messages {
            for call in priorMsg.toolCalls where call.id == toolCallID {
                if let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON),
                   let path = dict[AgentToolTokens.pathParam] as? String,
                   !path.isEmpty {
                    return path
                }
            }
        }
        return nil
    }
}

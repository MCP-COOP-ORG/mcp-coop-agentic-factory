// ABOUTME: EngineRuntime/Caching/CacheAwareContextCompactor.swift
// ROLE: Детерминированный компактор старых tool_result Контура #5 при остывшем кеше, переполнении окна модели или в Rate-Limit Mode.
// BOUNDARIES: Чистая nonisolated-структура без состояния и I/O; запрещены мутации системного промпта, недавней рабочей памяти и зависимость от SwiftUI.
// CONTEXT: Вызывается из AgentReActLoopRunner и CognitiveNodeChainExecutor на основе сигналов BranchPromptCacheCoordinator и порогов LLMRateLimitTokens и AgentCacheTokens.

package import Domain
import CommonFoundation
import Foundation

/// Результат применения детерминированного маскирования контекста Контура #5.
package struct ContextCompactionResult: Sendable, Equatable {
    package let messages: [LLMChatMessage]
    package let compactionApplied: Bool
    package let compactedMessagesCount: Int
    package let savedTokens: Int

    package init(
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

/// Чистый компонент детерминированного маскирования старых выводов инструментов Контура #5 с использованием
/// `SHA256Digest` и `LLMRateLimitTokens`.
package struct CacheAwareContextCompactor: Sendable {
    package init() {}

    /// Оценивает суммарное число входных токенов системного промпта и истории сообщений.
    package static func estimateConversationTokens(
        systemPrompt: String?,
        messages: [LLMChatMessage]
    ) -> Int {
        var total = 0
        if let systemPrompt, !systemPrompt.isEmpty {
            total += HarnessTokens.estimateTokens(for: systemPrompt)
        }
        for msg in messages {
            total += HarnessTokens.estimateTokens(for: msg.content)
        }
        return total
    }

    /// Выполняет детерминированное маскирование старых `tool_result` при остывшем кеше, переполнении окна или в
    /// `Rate-Limit Mode`.
    package static func compactIfNeeded(
        messages: [LLMChatMessage],
        systemPrompt: String?,
        windowState: AgentCacheWindowState,
        shouldRunColdCacheCompaction: Bool,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        modelContextWindowTokens: Int? = nil
    ) -> ContextCompactionResult {
        let baseThreshold = rateLimitMode.isRateLimited
            ? LLMRateLimitTokens.rateLimitedCompactionTokenThreshold
            : AgentCacheTokens.compactionTokenThreshold
        let effectiveTokenThreshold: Int = if let window = modelContextWindowTokens, window > 0 {
            max(1, min(baseThreshold, Int(Double(window) * AgentCacheTokens.proactiveContextWindowRatio)))
        } else {
            baseThreshold
        }
        let protectedCount = rateLimitMode.isRateLimited
            ? LLMRateLimitTokens.rateLimitedProtectedRecentMessagesCount
            : AgentCacheTokens.protectedRecentMessagesCount
        let minMaskingChars = rateLimitMode.isRateLimited
            ? LLMRateLimitTokens.rateLimitedMinMaskingContentCharacters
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

        return compactCandidateMessages(
            messages: messages,
            candidateRange: 0 ..< (messages.count - protectedCount),
            minMaskingChars: minMaskingChars
        )
    }

    private static func compactCandidateMessages(
        messages: [LLMChatMessage],
        candidateRange: Range<Int>,
        minMaskingChars: Int
    ) -> ContextCompactionResult {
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

            let originalTokens = HarnessTokens.estimateTokens(for: msg.content)
            let passport = buildCompactedPassport(
                for: msg,
                in: messages,
                originalTokens: originalTokens
            )

            let compactedTokens = HarnessTokens.estimateTokens(for: passport)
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

    private static func buildCompactedPassport(
        for msg: LLMChatMessage,
        in messages: [LLMChatMessage],
        originalTokens: Int
    ) -> String {
        let resolvedToolName = resolveToolName(for: msg, in: messages)
        if resolvedToolName == AgentToolTokens.readFileToolName {
            let path = extractPath(for: msg.toolCallID, in: messages) ?? AgentToolTokens.readFileToolName
            let shortHash = SHA256Digest.shortHex(
                for: msg.content,
                length: AgentCacheTokens.shortHashPrefixLength
            )
            let lineCount = msg.content.components(separatedBy: .newlines).count
            return AgentCacheTokens.makeCompactedReadFilePassport(
                path: path,
                shortHash: shortHash,
                lineCount: lineCount
            )
        }
        if resolvedToolName == AgentToolTokens.runCommandToolName {
            let lines = msg.content.components(separatedBy: .newlines)
            let headLines = lines.prefix(AgentCacheTokens.previewHeadLinesCount)
                .joined(separator: AgentToolTokens.newlineString)
            let tailLines = lines.suffix(AgentCacheTokens.previewTailLinesCount)
                .joined(separator: AgentToolTokens.newlineString)
            return AgentCacheTokens.makeCompactedCommandPassport(
                lineCount: lines.count,
                headPreview: headLines,
                tailPreview: tailLines
            )
        }
        let toolName = resolvedToolName ?? AgentCacheTokens.fallbackGenericToolName
        return AgentCacheTokens.makeCompactedGenericToolPassport(
            toolName: toolName,
            originalTokens: originalTokens
        )
    }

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
                guard let data = call.argumentsJSON.data(using: .utf8),
                      let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let path = dict[AgentToolTokens.pathParam] as? String,
                      !path.isEmpty else {
                    continue
                }
                return path
            }
        }
        return nil
    }
}

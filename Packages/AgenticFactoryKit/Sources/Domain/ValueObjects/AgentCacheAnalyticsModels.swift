// ABOUTME: Domain/ValueObjects/AgentCacheAnalyticsModels.swift
// ROLE: Модели 5-контурной аналитики кэширования одного шага LLM (AgentStepCacheAnalytics) и ключи ветки.
// BOUNDARIES: Запрещены координаторы кэша рантайма и мутабельные хранилища сессий.
// CONTEXT: Метрики эффективности кэширования промпта и причины сброса контекстного кэша на шаге рассуждения.

package import Foundation

/// Единый канонический ключ изоляции кэша когнитивной ветки по сессии, роли агента и модулю.
package struct AgentBranchCacheKey: Hashable, Sendable, Codable {
    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let moduleKind: AgentModelModuleKind

    package init(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.moduleKind = moduleKind
    }
}

/// Состояние температурного окна серверного префиксного кэша Контура #1.
package enum AgentCacheWindowState: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case hot
    case coldExpired = "cold_expired"
}

/// Причина сброса или обновления серверного префиксного кэша Контура #1.
package enum AgentCacheBustReason: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case none
    case coldStart = "cold_start"
    case ttlExpired = "ttl_expired"
    case systemPromptRefreshed = "system_prompt_refreshed"
    case toolsChanged = "tools_changed"
    case compactionApplied = "compaction_applied"
    case modelFallback = "model_fallback"
}

/// Полная 5-контурная аналитика кэширования одного шага LLM.
package struct AgentStepCacheAnalytics: Codable, Sendable, Equatable, Hashable {
    /// Контур #1: состояние 5-минутного окна серверного кэша.
    package let windowState: AgentCacheWindowState
    /// Контур #1: причина инвалидации префикса на данном шаге.
    package let cacheBustReason: AgentCacheBustReason
    /// Контур #1: короткий SHA-256 дайджест канонического префикса.
    package let prefixHash: String
    /// Контур #1: флаг заморозки systemPrompt в рамках 5-минутного окна.
    package let isSystemPromptPinned: Bool
    /// Контур #2: количество токенов соседних веток, отсечённых изоляцией.
    package let branchIsolatedSavedTokens: Int
    /// Контур #3: количество токенов, сэкономленных за счёт Progressive Disclosure.
    package let progressiveDisclosureSavedTokens: Int
    /// Контур #4: количество срабатываний детерминированного SHA-256 Read Cache.
    package let readCacheHitsCount: Int
    /// Контур #4: количество токенов, сэкономленных за счёт замены повторных чтений.
    package let readCacheSavedTokens: Int
    /// Контур #5: применялось ли маскирование старых наблюдений (Observation Masking).
    package let compactionApplied: Bool
    /// Контур #5: количество замаскированных сообщений tool_result.
    package let compactedMessagesCount: Int
    /// Контур #5: количество токенов, сэкономленных за счёт маскирования.
    package let compactionSavedTokens: Int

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

    package init(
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

    /// Суммарное количество токенов, сэкономленных локальными контурами рантайма (Контуры #2–#5).
    package var totalLocallySavedTokens: Int {
        branchIsolatedSavedTokens
            + progressiveDisclosureSavedTokens
            + readCacheSavedTokens
            + compactionSavedTokens
    }

    package static let zero = AgentStepCacheAnalytics()
}

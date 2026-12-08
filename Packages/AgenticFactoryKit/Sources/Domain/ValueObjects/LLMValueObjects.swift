// ABOUTME: Domain/ValueObjects/LLMValueObjects.swift
// ROLE: Вспомогательные значимые типы конфигурации LLM-запроса (LLMTemperature, LLMTopP, LLMStopReason).
// BOUNDARIES: Запрещены сетевой стек и UI-представления ползунков настроек.
// CONTEXT: Вспомогательные значимые типы конфигурации генерации, температурных параметров и причин завершения ответа.

import Foundation

/// Режим исполнения когнитивного пайплайна агента:
/// - `.loop` (Loop Engineering): классический линейный ReAct-цикл.
/// - `.graph` (Graph Engineering): когнитивный граф состояний Think ⇄ Decide → Execute.
package enum AgentEngineeringMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case loop
    case graph

    package var id: String {
        rawValue
    }
}

/// Единый режим работы с квотами и лимитами запросов к API провайдеров LLM.
package enum AgentAPIRateLimitMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case unlimited
    case rateLimited

    package var id: String {
        rawValue
    }

    package var isRateLimited: Bool {
        self == .rateLimited
    }
}

/// Тип когнитивного модуля в контуре пайплайна агента:
/// - `Think` (`think`): модуль мышления и генерации живых ответов в чат.
/// - `Decide` (`decide`): модуль высокоуровневых решений и планов.
/// - `Execute` (`execute`): модуль генерации кода и исполнения инструментов.
package enum AgentModelModuleKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case thinking = "think"
    case decision = "decide"
    case execution = "execute"

    package var id: String {
        rawValue
    }

    /// Человекочитаемое название когнитивного модуля (`Think`, `Decide`, `Execute`).
    package var displayLabel: String {
        switch self {
        case .thinking:
            "Think"
        case .decision:
            "Decide"
        case .execution:
            "Execute"
        }
    }
}

/// Нормализованная статистика расхода токенов одного обращения к LLM по конвенциям OpenTelemetry GenAI.
package struct LLMTokenUsage: Sendable, Equatable, Hashable, Codable {
    /// Общее количество входных токенов (uncached + cacheRead + cacheCreation).
    package let inputTokens: Int
    /// Количество сгенерированных выходных токенов.
    package let outputTokens: Int
    /// Количество входных токенов, прочитанных из кэша промпта.
    package let cacheReadInputTokens: Int
    /// Количество входных токенов, записанных в кэш промпта.
    package let cacheCreationInputTokens: Int
    /// Количество токенов внутреннего рассуждения (reasoning_tokens).
    package let reasoningOutputTokens: Int

    private enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case reasoningOutputTokens = "reasoning_output_tokens"
    }

    package init(
        inputTokens: Int,
        outputTokens: Int,
        cacheReadInputTokens: Int = 0,
        cacheCreationInputTokens: Int = 0,
        reasoningOutputTokens: Int = 0
    ) {
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
        self.cacheReadInputTokens = max(0, cacheReadInputTokens)
        self.cacheCreationInputTokens = max(0, cacheCreationInputTokens)
        self.reasoningOutputTokens = max(0, reasoningOutputTokens)
    }

    /// Некешированный остаток входных токенов.
    package var uncachedInputTokens: Int {
        max(0, inputTokens - cacheReadInputTokens - cacheCreationInputTokens)
    }

    /// Суммарное количество токенов шага (inputTokens + outputTokens).
    package var totalTokens: Int {
        inputTokens + outputTokens
    }

    /// Доля попадания в кэш входного контекста (0.0 ... 1.0).
    package var cacheHitRate: Double {
        guard inputTokens > 0 else { return 0 }
        return min(1.0, max(0.0, Double(cacheReadInputTokens) / Double(inputTokens)))
    }

    /// Процент попадания в кэш в целых процентах (0 ... 100).
    package var cacheHitPercentage: Int {
        Int((cacheHitRate * 100.0).rounded())
    }

    package static let zero = LLMTokenUsage(
        inputTokens: 0,
        outputTokens: 0,
        cacheReadInputTokens: 0,
        cacheCreationInputTokens: 0,
        reasoningOutputTokens: 0
    )

    package static func + (lhs: LLMTokenUsage, rhs: LLMTokenUsage) -> LLMTokenUsage {
        LLMTokenUsage(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheReadInputTokens: lhs.cacheReadInputTokens + rhs.cacheReadInputTokens,
            cacheCreationInputTokens: lhs.cacheCreationInputTokens + rhs.cacheCreationInputTokens,
            reasoningOutputTokens: lhs.reasoningOutputTokens + rhs.reasoningOutputTokens
        )
    }
}

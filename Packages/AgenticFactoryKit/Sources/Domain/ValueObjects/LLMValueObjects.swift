// ABOUTME: Domain/ValueObjects/LLMValueObjects.swift
// ROLE: Базовые значимые типы LLM-пайплайна: режимы инженерии, когнитивные модули и статистика токенов.
// BOUNDARIES: Запрещены сетевые клиенты, зависимости от провайдеров API и UI-компонентов.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Режим исполнения когнитивного пайплайна агента:
/// - `.loop` (Loop Engineering): классический линейный ReAct-цикл.
/// - `.graph` (Graph Engineering): когнитивный граф состояний [THK] ⇄ [DEC] → [EXC].
package enum AgentEngineeringMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case loop = "loop"
    case graph = "graph"

    package var id: String { rawValue }
}

/// Единый режим работы с квотами и лимитами запросов к API провайдеров LLM.
package enum AgentAPIRateLimitMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case unlimited = "unlimited"
    case rateLimited = "rateLimited"

    package var id: String { rawValue }

    package var isRateLimited: Bool {
        self == .rateLimited
    }
}

/// Тип когнитивного модуля в контуре пайплайна агента:
/// - `[THK]` (Thinking): модуль мышления и генерации живых ответов в чат.
/// - `[DEC]` (Decision): модуль высокоуровневых решений и планов.
/// - `[EXC]` (Execution): модуль генерации кода и исполнения инструментов.
package enum AgentModelModuleKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case thinking = "THK"
    case decision = "DEC"
    case execution = "EXC"

    package var id: String { rawValue }

    private static let tileIDInfix = "_pipeline_model_"

    /// Код модуля в квадратных скобках ([THK], [DEC], [EXC]).
    package var bracketedBadge: String {
        "[\(rawValue)]"
    }

    /// Генерирует детерминированный ID плитки модуля для конкретного кода агента ("MA_pipeline_model_thk").
    package func tileID(for actorCode: String) -> String {
        "\(actorCode)\(Self.tileIDInfix)\(rawValue.lowercased())"
    }

    /// Восстанавливает тип когнитивного модуля по ID плитки.
    package static func moduleKind(fromTileID tileID: String) -> AgentModelModuleKind? {
        let normalizedID = tileID.lowercased()
        for kind in allCases where normalizedID.contains("\(tileIDInfix)\(kind.rawValue.lowercased())") {
            return kind
        }
        return nil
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

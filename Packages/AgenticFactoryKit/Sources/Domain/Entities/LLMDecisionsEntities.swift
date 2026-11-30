// ABOUTME: Domain/Entities/LLMDecisionsEntities.swift
// ROLE: Доменные сущности запроса и ответа негенеративного Decisions API (LLMDecisionsRequest, LLMDecisionsResponse).
// BOUNDARIES: Запрещены сетевой транспорт, парсинг JSON wire-форматов и UI-компоненты.
// CONTEXT: Модели прямого обращения к System One Decisions API для быстрого выбора инструментов без рассуждений.

import Foundation

/// Неизменяемый запрос к негенеративному эндпоинту Decisions API.
package struct LLMDecisionsRequest: Sendable, Equatable, Hashable {
    package let model: LLMModelDescriptor
    package let apiKey: String
    package let inputBlocks: [LLMDecisionInputBlock]
    package let questions: [String: LLMDecisionQuestionPayload]

    package init(
        model: LLMModelDescriptor,
        apiKey: String,
        inputBlocks: [LLMDecisionInputBlock],
        questions: [String: LLMDecisionQuestionPayload]
    ) {
        self.model = model
        self.apiKey = apiKey
        self.inputBlocks = inputBlocks
        self.questions = questions
    }

    /// Удобный инициализатор для простого текстового контекста.
    package init(
        model: LLMModelDescriptor,
        apiKey: String,
        inputText: String,
        questions: [String: LLMDecisionQuestionPayload]
    ) {
        self.init(
            model: model,
            apiKey: apiKey,
            inputBlocks: [.text(inputText)],
            questions: questions
        )
    }
}

/// Нормализованный ответ Decisions API с калиброванными ответами и нулевым расходом выходных токенов.
package struct LLMDecisionsResponse: Sendable, Equatable, Hashable {
    package let answers: [String: LLMDecisionAnswerPayload]
    package let usage: LLMTokenUsage

    package init(
        answers: [String: LLMDecisionAnswerPayload],
        usage: LLMTokenUsage
    ) {
        self.answers = answers
        self.usage = LLMTokenUsage(
            inputTokens: usage.inputTokens,
            outputTokens: 0,
            cacheReadInputTokens: usage.cacheReadInputTokens,
            cacheCreationInputTokens: usage.cacheCreationInputTokens,
            reasoningOutputTokens: 0
        )
    }
}

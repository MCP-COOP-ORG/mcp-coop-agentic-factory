//
//  LLMDecisionsDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели, токены протокола, примитивы вопросов/ответов (noul, choice, score) и пороги негенеративного System One Decisions API (SDD con-runtime-decisions-api AC-1..AC-8 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Канонические константы, ключи протокола и пороги Decisions API (Zero Magic Numbers & Strings)

/// Единый реестр канонических URL-эндпоинтов, сетевых ключей, системных идентификаторов вопросов и порогов уверенности негенеративного `Decisions API` (`SDD con-runtime-decisions-api AC-1..AC-7`).
nonisolated public enum DecisionsAPITokens: Sendable {
    // Эндпоинты и сетевые пути диалектов Decisions API
    public static let googleDecisionsEndpoint = "https://generativelanguage.googleapis.com/v1beta/decisions"
    public static let openRouterDecisionsEndpoint = "https://openrouter.ai/api/alpha/decisions"
    public static let googleDecisionsPath = "/v1beta/decisions"
    public static let openRouterDecisionsPath = "/api/alpha/decisions"
    public static let decisionsPathSuffix = "/decisions"
    public static let v1BetaPathSuffix = "/v1beta"
    public static let apiAlphaPathSuffix = "/api/alpha"
    public static let v1PathSuffix = "/v1"
    public static let googleGenerativeLanguageHost = "generativelanguage.googleapis.com"

    // Ограничения валидации ключей вопросов ([A-Za-z0-9_-]{1,64})
    public static let maxQuestionKeyLength = 64

    // Канонические ключи системных вопросов контуров [DEC], Safety Classifier и Foreman
    public static let systemCanResolveQuestionKey = "can_resolve_without_user"
    public static let safetyVerdictQuestionKey = "safety_verdict"
    public static let safetyHazardQuestionKey = "is_destructive_or_exfiltration"
    public static let foremanProgressQuestionKey = "is_making_progress"
    public static let foremanActionQuestionKey = "foreman_action"
    public static let legacyPrimaryQuestionKey = "primary_question"

    // Канонические ключи вариантов для контуров Safety Classifier и Foreman
    public static let safetyOptionAllow = "allow"
    public static let safetyOptionAsk = "ask"
    public static let safetyOptionBlock = "block"
    public static let foremanOptionContinueFixing = "continue_fixing"
    public static let foremanOptionAbortAndReplan = "abort_and_replan"

    // Канонические пороги калиброванных вероятностей и уверенности (con-runtime-decisions-api Section 3)
    public static let canResolveProbabilityThreshold: Double = 0.50
    public static let choiceConfidenceEscalationThreshold: Double = 0.65
    public static let safetyAllowConfidenceThreshold: Double = 0.85
    public static let safetyBlockHazardProbabilityThreshold: Double = 0.50
    public static let foremanConsecutiveErrorTriggerCount: Int = 2
    public static let foremanMinProgressProbabilityThreshold: Double = 0.30
    public static let foremanAbortActionConfidenceThreshold: Double = 0.60

    // Ключи JSON-протокола и имена примитивов (Google Gemini & OpenRouter System One)
    public static let model = "model"
    public static let input = "input"
    public static let state = "state"
    public static let questions = "questions"
    public static let answers = "answers"
    public static let usage = "usage"
    public static let usageMetadata = "usageMetadata"
    public static let type = "type"
    public static let instructions = "instructions"
    public static let criteria = "criteria"
    public static let trueDescription = "true_description"
    public static let falseDescription = "false_description"
    public static let trueDescriptionCamel = "trueDescription"
    public static let falseDescriptionCamel = "falseDescription"

    public static let noul = "noul"
    public static let choice = "choice"
    public static let score = "score"

    public static let probability = "probability"
    public static let probabilities = "probabilities"
    public static let confidence = "confidence"
    public static let selected = "selected"
    public static let expectedScore = "expected_score"
    public static let expectedScoreCamel = "expectedScore"
    public static let legend = "legend"
    public static let answer = "answer"
    public static let value = "value"
    public static let booleanTrueKey = "true"
    public static let booleanFalseKey = "false"

    public static let totalInputTokens = "total_input_tokens"
    public static let promptTokens = "prompt_tokens"
    public static let inputTokens = "input_tokens"
    public static let promptTokenCountCamel = "promptTokenCount"
    public static let cacheReadInputTokens = "cache_read_input_tokens"
    public static let cachedTokens = "cached_tokens"
    public static let promptTokensDetails = "prompt_tokens_details"
    public static let cachedContentTokenCount = "cached_content_token_count"
    public static let cachedContentTokenCountCamel = "cachedContentTokenCount"

    public static let text = "text"
    public static let image = "image"
    public static let mimeType = "mime_type"
    public static let data = "data"
    public static let mediaResolution = "media_resolution"
    public static let modelsPrefix = "models/"
    public static let timeoutErrorMarker = "timed out after"
    private static let probabilityDecimalFormat = "%.2f"
    private static let posixLocaleIdentifier = "en_US_POSIX"

    /// Детерминированное POSIX-форматирование вероятностей и уверенности (`0.00` .. `1.00`) без зависимости от локали ОС (`100% DRY`).
    public static func formatProbability(_ value: Double) -> String {
        String(format: probabilityDecimalFormat, locale: Locale(identifier: posixLocaleIdentifier), value)
    }
}

// MARK: - Диалект сетевого протокола Decisions API (AC-1)

/// Сетевой диалект негенеративного `Decisions API` (`AC-1`):
/// - `.googleGemini`: прямой эндпоинт `POST https://generativelanguage.googleapis.com/v1beta/decisions` (`x-goog-api-key`, корневое поле `"input"`).
/// - `.openRouterSystemOne`: шлюз OpenRouter / System One `POST https://openrouter.ai/api/alpha/decisions` (`Authorization: Bearer`, корневое поле `"state"`).
nonisolated public enum LLMDecisionsDialectKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case googleGemini
    case openRouterSystemOne
}

// MARK: - Мультимодальный входной блок состояния / контекста (AC-1)

/// Блок входного состояния (`input` / `state`) для оценки вопросов в `Decisions API`.
nonisolated public enum LLMDecisionInputBlock: Sendable, Equatable, Hashable, Codable {
    case text(String)
    case image(mimeType: String, base64Data: String, resolution: String? = nil)

    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case mimeType = "mime_type"
        case data
        case resolution = "media_resolution"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let blockType = try container.decode(String.self, forKey: .type)
        switch blockType {
        case DecisionsAPITokens.text:
            let content = try container.decode(String.self, forKey: .text)
            self = .text(content)
        case DecisionsAPITokens.image:
            let mimeType = try container.decode(String.self, forKey: .mimeType)
            let base64Data = try container.decode(String.self, forKey: .data)
            let resolution = try container.decodeIfPresent(String.self, forKey: .resolution)
            self = .image(mimeType: mimeType, base64Data: base64Data, resolution: resolution)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unsupported decision input block type: \(blockType)"
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .text(content):
            try container.encode(DecisionsAPITokens.text, forKey: .type)
            try container.encode(content, forKey: .text)
        case let .image(mimeType, base64Data, resolution):
            try container.encode(DecisionsAPITokens.image, forKey: .type)
            try container.encode(mimeType, forKey: .mimeType)
            try container.encode(base64Data, forKey: .data)
            try container.encodeIfPresent(resolution, forKey: .resolution)
        }
    }
}

// MARK: - Примитивы вопросов Decisions API: noul, choice, score (AC-1, AC-3)

/// Типизированное описание атомарного вопроса `Decisions API` (`noul`, `choice`, `score`).
nonisolated public enum LLMDecisionQuestionPayload: Sendable, Equatable, Hashable, Codable {
    /// Бинарное утверждение истинности (`true` / `false`) с опциональными семантическими пояснениями полюсов.
    case noul(instructions: String, trueDescription: String? = nil, falseDescription: String? = nil)
    /// Выбор одной альтернативы из взаимоисключающего набора `[optionKey: criterionDescription]`.
    case choice(instructions: String, criteria: [String: String])
    /// Оценка по упорядоченной рубрике уровней `[level0, level1, ...]`.
    case score(instructions: String, criteria: [String])

    /// Каноническое строковое имя примитива (`"noul"`, `"choice"`, `"score"`).
    public var primitiveType: String {
        switch self {
        case .noul:
            return DecisionsAPITokens.noul
        case .choice:
            return DecisionsAPITokens.choice
        case .score:
            return DecisionsAPITokens.score
        }
    }

    /// Текст инструкции/утверждения вопроса.
    public var instructions: String {
        switch self {
        case let .noul(instructions, _, _),
             let .choice(instructions, _),
             let .score(instructions, _):
            return instructions
        }
    }

    private struct OptionPairItem: Decodable {
        let key: String
        let description: String
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case instructions
        case criteria
        case options
        case rubricLevels = "rubric_levels"
        case rubricLevelsCamel = "rubricLevels"
        case trueDescription = "true_description"
        case falseDescription = "false_description"
        case trueDescriptionCamel = "trueDescription"
        case falseDescriptionCamel = "falseDescription"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawType = try container.decode(String.self, forKey: .type)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let instructions = try container.decode(String.self, forKey: .instructions)

        switch rawType {
        case DecisionsAPITokens.noul:
            let trueDesc = try container.decodeIfPresent(String.self, forKey: .trueDescription)
                ?? container.decodeIfPresent(String.self, forKey: .trueDescriptionCamel)
            let falseDesc = try container.decodeIfPresent(String.self, forKey: .falseDescription)
                ?? container.decodeIfPresent(String.self, forKey: .falseDescriptionCamel)
            self = .noul(
                instructions: instructions,
                trueDescription: trueDesc?.trimmedNonEmpty,
                falseDescription: falseDesc?.trimmedNonEmpty
            )

        case DecisionsAPITokens.choice:
            if let criteriaMap = try? container.decode([String: String].self, forKey: .criteria) {
                self = .choice(instructions: instructions, criteria: criteriaMap)
            } else if let optionItems = try? container.decode([OptionPairItem].self, forKey: .options) {
                var mapped: [String: String] = [:]
                for item in optionItems {
                    mapped[item.key] = item.description
                }
                self = .choice(instructions: instructions, criteria: mapped)
            } else if let optionsMap = try? container.decode([String: String].self, forKey: .options) {
                self = .choice(instructions: instructions, criteria: optionsMap)
            } else {
                self = .choice(instructions: instructions, criteria: [:])
            }

        case DecisionsAPITokens.score:
            let levels = (try? container.decode([String].self, forKey: .criteria))
                ?? (try? container.decode([String].self, forKey: .rubricLevels))
                ?? (try? container.decode([String].self, forKey: .rubricLevelsCamel))
                ?? []
            self = .score(instructions: instructions, criteria: levels)

        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unsupported decision question primitive type: \(rawType)"
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .noul(instructions, trueDescription, falseDescription):
            try container.encode(DecisionsAPITokens.noul, forKey: .type)
            try container.encode(instructions, forKey: .instructions)
            try container.encodeIfPresent(trueDescription?.trimmedNonEmpty, forKey: .trueDescription)
            try container.encodeIfPresent(falseDescription?.trimmedNonEmpty, forKey: .falseDescription)

        case let .choice(instructions, criteria):
            try container.encode(DecisionsAPITokens.choice, forKey: .type)
            try container.encode(instructions, forKey: .instructions)
            try container.encode(criteria, forKey: .criteria)

        case let .score(instructions, criteria):
            try container.encode(DecisionsAPITokens.score, forKey: .type)
            try container.encode(instructions, forKey: .instructions)
            try container.encode(criteria, forKey: .criteria)
        }
    }
}

// MARK: - Калиброванные ответы Decisions API (AC-1)

/// Калиброванный вероятностный ответ на один вопрос `Decisions API`.
nonisolated public enum LLMDecisionAnswerPayload: Sendable, Equatable, Hashable, Codable {
    case noul(probability: Double, confidence: Double)
    case choice(selected: String, probabilities: [String: Double], confidence: Double)
    case score(expectedScore: Double, probabilities: [String: Double], legend: [String], confidence: Double)

    /// Калиброванная уверенность модели (`0.0 ... 1.0`) по данному вопросу.
    public var confidence: Double {
        switch self {
        case let .noul(_, confidence),
             let .choice(_, _, confidence),
             let .score(_, _, _, confidence):
            return confidence
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case probability
        case selected
        case expectedScore = "expected_score"
        case probabilities
        case legend
        case confidence
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawType = try container.decode(String.self, forKey: .type)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let confidence = try container.decode(Double.self, forKey: .confidence)

        switch rawType {
        case DecisionsAPITokens.noul:
            let probability = try container.decode(Double.self, forKey: .probability)
            self = .noul(probability: probability, confidence: confidence)
        case DecisionsAPITokens.choice:
            let selected = try container.decode(String.self, forKey: .selected)
            let probabilities = try container.decode([String: Double].self, forKey: .probabilities)
            self = .choice(selected: selected, probabilities: probabilities, confidence: confidence)
        case DecisionsAPITokens.score:
            let expectedScore = try container.decode(Double.self, forKey: .expectedScore)
            let probabilities = try container.decode([String: Double].self, forKey: .probabilities)
            let legend = try container.decodeIfPresent([String].self, forKey: .legend) ?? []
            self = .score(expectedScore: expectedScore, probabilities: probabilities, legend: legend, confidence: confidence)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unsupported decision answer primitive type: \(rawType)"
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .noul(probability, confidence):
            try container.encode(DecisionsAPITokens.noul, forKey: .type)
            try container.encode(probability, forKey: .probability)
            try container.encode(confidence, forKey: .confidence)
        case let .choice(selected, probabilities, confidence):
            try container.encode(DecisionsAPITokens.choice, forKey: .type)
            try container.encode(selected, forKey: .selected)
            try container.encode(probabilities, forKey: .probabilities)
            try container.encode(confidence, forKey: .confidence)
        case let .score(expectedScore, probabilities, legend, confidence):
            try container.encode(DecisionsAPITokens.score, forKey: .type)
            try container.encode(expectedScore, forKey: .expectedScore)
            try container.encode(probabilities, forKey: .probabilities)
            try container.encode(legend, forKey: .legend)
            try container.encode(confidence, forKey: .confidence)
        }
    }
}

// MARK: - Запрос и ответ клиента Decisions API (AC-1)

/// Неизменяемый запрос к негенеративному эндпоинту `Decisions API` (`0` истории чата, `0` выходных токенов).
nonisolated public struct LLMDecisionsRequest: Sendable, Equatable, Hashable {
    public let model: LLMModelDescriptor
    public let apiKey: String
    public let inputBlocks: [LLMDecisionInputBlock]
    public let questions: [String: LLMDecisionQuestionPayload]

    public init(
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

    /// Удобный инициализатор для текстового состояния (`inputBlocks = [.text(inputText)]`).
    public init(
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

/// Нормализованный ответ `Decisions API` со словарём калиброванных ответов и гарантией `usage.outputTokens == 0` (`AC-1`).
nonisolated public struct LLMDecisionsResponse: Sendable, Equatable, Hashable {
    public let answers: [String: LLMDecisionAnswerPayload]
    public let usage: LLMTokenUsage

    public init(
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

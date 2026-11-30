// ABOUTME: Domain/ValueObjects/LLMDecisionModels.swift
// ROLE: Доменные модели контура быстрых решений (System One Decisions API): вердикты, кандидаты и контекст вызова.
// BOUNDARIES: Запрещены сетевые клиенты URLSession, генерация промптов и UI-компоненты.
// CONTEXT: Доменные контракты и токены негенеративного контура принятия решений Decisions API.

import CommonFoundation
import Foundation

/// Единый реестр канонических констант и синтаксических токенов протокола Decisions API.
package enum DecisionsAPITokens: Sendable {
    package static let googleDecisionsEndpoint = "https://generativelanguage.googleapis.com/v1beta/decisions"
    package static let openRouterDecisionsEndpoint = "https://openrouter.ai/api/alpha/decisions"
    package static let googleDecisionsPath = "/v1beta/decisions"
    package static let openRouterDecisionsPath = "/api/alpha/decisions"
    package static let decisionsPathSuffix = "/decisions"
    package static let v1BetaPathSuffix = "/v1beta"
    package static let apiAlphaPathSuffix = "/api/alpha"
    package static let v1PathSuffix = "/v1"
    package static let googleGenerativeLanguageHost = "generativelanguage.googleapis.com"
    package static let maxQuestionKeyLength = 64

    package static let systemCanResolveQuestionKey = "can_resolve_without_user"
    package static let safetyVerdictQuestionKey = "safety_verdict"
    package static let safetyHazardQuestionKey = "is_destructive_or_exfiltration"
    package static let foremanProgressQuestionKey = "is_making_progress"
    package static let foremanActionQuestionKey = "foreman_action"

    package static let safetyOptionAllow = "allow"
    package static let safetyOptionAsk = "ask"
    package static let safetyOptionBlock = "block"
    package static let foremanOptionContinueFixing = "continue_fixing"
    package static let foremanOptionAbortAndReplan = "abort_and_replan"

    package static let canResolveProbabilityThreshold: Double = 0.50
    package static let choiceConfidenceEscalationThreshold: Double = 0.65
    package static let safetyAllowConfidenceThreshold: Double = 0.85
    package static let safetyBlockHazardProbabilityThreshold: Double = 0.50
    package static let foremanConsecutiveErrorTriggerCount: Int = 2
    package static let foremanMinProgressProbabilityThreshold: Double = 0.30
    package static let foremanAbortActionConfidenceThreshold: Double = 0.60

    package static let noul = "noul"
    package static let choice = "choice"
    package static let score = "score"

    package static let text = "text"
    package static let image = "image"
    private static let probabilityDecimalFormat = "%.2f"

    /// Детерминированное POSIX-форматирование вероятностей (0.00 .. 1.00).
    package static func formatProbability(_ value: Double) -> String {
        // Статичный формат "%.2f" с одним Double-аргументом безопасен для String(format:).
        unsafe String(
            format: probabilityDecimalFormat,
            locale: Locale(identifier: SharedUnitTokens.posixLocaleIdentifier),
            value
        )
    }
}

/// Сетевой диалект негенеративного Decisions API.
package enum LLMDecisionsDialectKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case googleGemini
    case openRouterSystemOne
}

/// Блок входного состояния (input / state) для оценки вопросов в Decisions API.
package enum LLMDecisionInputBlock: Sendable, Equatable, Hashable, Codable {
    case text(String)
    case image(mimeType: String, base64Data: String, resolution: String? = nil)

    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case mimeType = "mime_type"
        case data
        case resolution = "media_resolution"
    }

    package init(from decoder: any Decoder) throws {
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

    package func encode(to encoder: any Encoder) throws {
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

/// Типизированное описание атомарного вопроса Decisions API (noul, choice, score).
package enum LLMDecisionQuestionPayload: Sendable, Equatable, Hashable, Codable {
    /// Бинарное утверждение истинности (true / false).
    case noul(instructions: String, trueDescription: String? = nil, falseDescription: String? = nil)
    /// Выбор одной альтернативы из набора [optionKey: criterionDescription].
    case choice(instructions: String, criteria: [String: String])
    /// Оценка по упорядоченной рубрике уровней [level0, level1, ...].
    case score(instructions: String, criteria: [String])

    package var primitiveType: String {
        switch self {
        case .noul:
            DecisionsAPITokens.noul
        case .choice:
            DecisionsAPITokens.choice
        case .score:
            DecisionsAPITokens.score
        }
    }

    package var instructions: String {
        switch self {
        case let .noul(instructions, _, _),
             let .choice(instructions, _),
             let .score(instructions, _):
            instructions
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

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawType = try container.decode(String.self, forKey: .type)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let instructions = try container.decode(String.self, forKey: .instructions)

        switch rawType {
        case DecisionsAPITokens.noul:
            let trueDesc = try (container.decodeIfPresent(String.self, forKey: .trueDescription)
                ?? container.decodeIfPresent(String.self, forKey: .trueDescriptionCamel))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let falseDesc = try (container.decodeIfPresent(String.self, forKey: .falseDescription)
                ?? container.decodeIfPresent(String.self, forKey: .falseDescriptionCamel))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            self = .noul(
                instructions: instructions,
                trueDescription: (trueDesc?.isEmpty == false) ? trueDesc : nil,
                falseDescription: (falseDesc?.isEmpty == false) ? falseDesc : nil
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

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .noul(instructions, trueDescription, falseDescription):
            try container.encode(DecisionsAPITokens.noul, forKey: .type)
            try container.encode(instructions, forKey: .instructions)
            try container.encodeIfPresent(trueDescription, forKey: .trueDescription)
            try container.encodeIfPresent(falseDescription, forKey: .falseDescription)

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

/// Калиброванный вероятностный ответ на один вопрос Decisions API.
package enum LLMDecisionAnswerPayload: Sendable, Equatable, Hashable, Codable {
    case noul(probability: Double, confidence: Double)
    case choice(selected: String, probabilities: [String: Double], confidence: Double)
    case score(expectedScore: Double, probabilities: [String: Double], legend: [String], confidence: Double)

    /// Калиброванная уверенность модели (0.0 ... 1.0) по данному вопросу.
    package var confidence: Double {
        switch self {
        case let .noul(_, confidence),
             let .choice(_, _, confidence),
             let .score(_, _, _, confidence):
            confidence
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

    package init(from decoder: any Decoder) throws {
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
            self = .score(
                expectedScore: expectedScore,
                probabilities: probabilities,
                legend: legend,
                confidence: confidence
            )
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unsupported decision answer primitive type: \(rawType)"
            )
        }
    }

    package func encode(to encoder: any Encoder) throws {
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

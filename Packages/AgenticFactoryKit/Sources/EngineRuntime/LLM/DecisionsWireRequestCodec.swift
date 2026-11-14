// ABOUTME: EngineRuntime/LLM/DecisionsWireRequestCodec.swift
// ROLE: Валидация ключей вопросов и каноническое кодирование запросов негенеративного System One Decisions API.
// BOUNDARIES: Запрещены декодирование ответов, сетевой I/O, UI-зависимости и несортированная JSON-сериализация.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.5)

package import Domain
package import Foundation

/// Централизованный реестр wire-ключей и диагностических маркеров двухдиалектного протокола `Decisions API`.
package enum DecisionsWireTokens: Sendable {
    package static let defaultModelTitle = "Decisions API"
    package static let timeoutErrorMarker = "timed out after"

    static let modelsPrefix = "models/"
    static let model = "model"
    static let input = "input"
    static let state = "state"
    static let questions = "questions"
    static let answers = "answers"
    static let usage = "usage"
    static let usageMetadata = "usageMetadata"
    static let type = "type"
    static let mimeType = "mime_type"
    static let data = "data"
    static let mediaResolution = "media_resolution"
    static let instructions = "instructions"
    static let trueDescription = "true_description"
    static let falseDescription = "false_description"
    static let criteria = "criteria"
    static let legend = "legend"
    static let expectedScore = "expected_score"
    static let expectedScoreCamel = "expectedScore"
    static let selected = "selected"
    static let probability = "probability"
    static let probabilities = "probabilities"
    static let booleanTrueKey = "true"
    static let booleanFalseKey = "false"
    static let value = "value"
    static let answer = "answer"
    static let confidence = "confidence"
    static let totalInputTokens = "total_input_tokens"
    static let promptTokens = "prompt_tokens"
    static let inputTokens = "input_tokens"
    static let promptTokenCountCamel = "promptTokenCount"
    static let promptTokensDetails = "prompt_tokens_details"
    static let cacheReadInputTokens = "cache_read_input_tokens"
    static let cachedTokens = "cached_tokens"
    static let cachedContentTokenCount = "cached_content_token_count"
    static let cachedContentTokenCountCamel = "cachedContentTokenCount"

    static let trueWhenPrefix = "\nTrue when: "
    static let falseWhenPrefix = "\nFalse when: "

    static let emptyQuestionsError = "Decisions API request must include at least one question."
    static let invalidQuestionKeyPrefix = "Invalid Decisions API question key \""
    static let invalidQuestionKeySuffix = "\": must match ASCII [A-Za-z0-9_-]{1,64}."
    static let invalidResponseJSONError = "Decisions API returned malformed non-object JSON payload."
    static let missingAnswersFieldError = "Decisions API response is missing required \"answers\" dictionary."
    static let invalidAnswerEntryPrefix = "Decisions API returned malformed answer payload for question \""
    static let invalidAnswerEntrySuffix = "\"."
    static let unknownErrorFallback = "Decisions API returned an error payload."
    static let errorKey = "error"
    static let codeKey = "code"
}

/// Двухдиалектный сетевой кодек протокола `Decisions API` (`Google Gemini /v1beta/decisions` и `OpenRouter /api/alpha/decisions`).
package enum DecisionsWireCodec: Sendable {
    package static let defaultModelTitle = DecisionsWireTokens.defaultModelTitle

    private enum ASCIIBytes {
        static let upperRange: ClosedRange<UInt8> = 0x41...0x5A
        static let lowerRange: ClosedRange<UInt8> = 0x61...0x7A
        static let digitRange: ClosedRange<UInt8> = 0x30...0x39
        static let underscore: UInt8 = 0x5F
        static let hyphen: UInt8 = 0x2D
    }

    /// Проверяет соответствие идентификатора вопроса ограничению ASCII `[A-Za-z0-9_-]{1,64}`.
    package static func isValidQuestionKey(_ key: String) -> Bool {
        let utf8 = key.utf8
        guard !utf8.isEmpty, utf8.count <= DecisionsAPITokens.maxQuestionKeyLength else {
            return false
        }
        for byte in utf8 {
            let isAllowed = ASCIIBytes.upperRange.contains(byte)
                || ASCIIBytes.lowerRange.contains(byte)
                || ASCIIBytes.digitRange.contains(byte)
                || byte == ASCIIBytes.underscore
                || byte == ASCIIBytes.hyphen
            if !isAllowed {
                return false
            }
        }
        return true
    }

    /// Проверяет непустоту словаря вопросов и валидность каждого ключа перед сетевым запросом.
    package static func validateQuestions(
        _ questions: [String: LLMDecisionQuestionPayload]
    ) throws(LLMRuntimeError) {
        guard !questions.isEmpty else {
            throw .networkFailure(message: DecisionsWireTokens.emptyQuestionsError)
        }
        for key in questions.keys.sorted() {
            guard isValidQuestionKey(key) else {
                throw .networkFailure(
                    message: "\(DecisionsWireTokens.invalidQuestionKeyPrefix)\(key)\(DecisionsWireTokens.invalidQuestionKeySuffix)"
                )
            }
        }
    }

    /// Нормализует идентификатор модели для прямого API Google Gemini (снимая ведущий префикс `"models/"`).
    package static func normalizedModelIdentifier(
        _ rawIdentifier: String,
        for dialect: LLMDecisionsDialectKind
    ) -> String {
        let trimmed = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard dialect == .googleGemini else {
            return trimmed
        }
        if trimmed.lowercased().hasPrefix(DecisionsWireTokens.modelsPrefix) {
            return String(trimmed.dropFirst(DecisionsWireTokens.modelsPrefix.count))
        }
        return trimmed
    }

    /// Сериализует `LLMDecisionsRequest` в канонический JSON `Data` с сортировкой ключей для выбранного диалекта.
    package static func encodeRequestBody(
        for request: LLMDecisionsRequest,
        dialect: LLMDecisionsDialectKind
    ) throws -> Data {
        try validateQuestions(request.questions)

        let encodedInput = encodeInputBlocks(request.inputBlocks)
        var encodedQuestions: [String: [String: Any]] = [:]
        for (key, payload) in request.questions {
            encodedQuestions[key] = encodeQuestionPayload(payload, dialect: dialect)
        }

        let modelID = normalizedModelIdentifier(request.model.modelIdentifier, for: dialect)
        let inputFieldKey = (dialect == .googleGemini)
            ? DecisionsWireTokens.input
            : DecisionsWireTokens.state

        let body: [String: Any] = [
            DecisionsWireTokens.model: modelID,
            inputFieldKey: encodedInput,
            DecisionsWireTokens.questions: encodedQuestions
        ]

        return try LLMPromptCacheWirePolicy.serializeCanonicalJSON(body)
    }

    private static func encodeInputBlocks(_ blocks: [LLMDecisionInputBlock]) -> Any {
        if blocks.isEmpty {
            return ""
        }
        if blocks.count == 1, case let .text(singleText) = blocks[0] {
            return singleText
        }
        return blocks.map { block -> [String: Any] in
            switch block {
            case let .text(content):
                return [
                    DecisionsWireTokens.type: DecisionsAPITokens.text,
                    DecisionsAPITokens.text: content
                ]
            case let .image(mimeType, base64Data, resolution):
                var part: [String: Any] = [
                    DecisionsWireTokens.type: DecisionsAPITokens.image,
                    DecisionsWireTokens.mimeType: mimeType,
                    DecisionsWireTokens.data: base64Data
                ]
                if let cleanResolution = resolution?.trimmedNonEmpty {
                    part[DecisionsWireTokens.mediaResolution] = cleanResolution
                }
                return part
            }
        }
    }

    private static func encodeQuestionPayload(
        _ payload: LLMDecisionQuestionPayload,
        dialect: LLMDecisionsDialectKind
    ) -> [String: Any] {
        switch payload {
        case let .noul(instructions, trueDescription, falseDescription):
            let trueDesc = trueDescription?.trimmedNonEmpty
            let falseDesc = falseDescription?.trimmedNonEmpty
            if dialect == .googleGemini {
                var mergedInstructions = instructions
                if let trueDesc {
                    mergedInstructions += "\(DecisionsWireTokens.trueWhenPrefix)\(trueDesc)"
                }
                if let falseDesc {
                    mergedInstructions += "\(DecisionsWireTokens.falseWhenPrefix)\(falseDesc)"
                }
                return [
                    DecisionsWireTokens.type: DecisionsAPITokens.noul,
                    DecisionsWireTokens.instructions: mergedInstructions
                ]
            }
            var dict: [String: Any] = [
                DecisionsWireTokens.type: DecisionsAPITokens.noul,
                DecisionsWireTokens.instructions: instructions
            ]
            if let trueDesc {
                dict[DecisionsWireTokens.trueDescription] = trueDesc
            }
            if let falseDesc {
                dict[DecisionsWireTokens.falseDescription] = falseDesc
            }
            return dict

        case let .choice(instructions, criteria):
            return [
                DecisionsWireTokens.type: DecisionsAPITokens.choice,
                DecisionsWireTokens.instructions: instructions,
                DecisionsWireTokens.criteria: criteria
            ]

        case let .score(instructions, criteria):
            return [
                DecisionsWireTokens.type: DecisionsAPITokens.score,
                DecisionsWireTokens.instructions: instructions,
                DecisionsWireTokens.criteria: criteria
            ]
        }
    }
}

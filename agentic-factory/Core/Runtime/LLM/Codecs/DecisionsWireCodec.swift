//
//  DecisionsWireCodec.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM/Codecs
//  Кодек канонической JSON-сериализации запросов и детерминированного декодирования калиброванных ответов негенеративного System One Decisions API для диалектов Google Gemini и OpenRouter (SDD con-runtime-decisions-api AC-1 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Двухдиалектный сетевой кодек протокола `Decisions API` (`Google Gemini /v1beta/decisions` и `OpenRouter /api/alpha/decisions` — `AC-1`).
nonisolated public enum DecisionsWireCodec: Sendable {
    public static let defaultModelTitle = "Decisions API"

    // MARK: - Внутренние константы валидации и диагностики (Zero Magic)

    private enum ASCIIBytes {
        static let upperRange: ClosedRange<UInt8> = 0x41...0x5A
        static let lowerRange: ClosedRange<UInt8> = 0x61...0x7A
        static let digitRange: ClosedRange<UInt8> = 0x30...0x39
        static let underscore: UInt8 = 0x5F
        static let hyphen: UInt8 = 0x2D
    }

    private enum ErrorMessages {
        static let emptyQuestions = "Decisions API request must include at least one question."
        static let invalidQuestionKeyPrefix = "Invalid Decisions API question key \""
        static let invalidQuestionKeySuffix = "\": must match ASCII [A-Za-z0-9_-]{1,64}."
        static let invalidResponseJSON = "Decisions API returned malformed non-object JSON payload."
        static let missingAnswersField = "Decisions API response is missing required \"answers\" dictionary."
        static let invalidAnswerEntryPrefix = "Decisions API returned malformed answer payload for question \""
        static let invalidAnswerEntrySuffix = "\"."
        static let unknownErrorFallback = "Decisions API returned an error payload."
        static let errorKey = "error"
        static let codeKey = "code"
    }

    // MARK: - Валидация ключей вопросов ([A-Za-z0-9_-]{1,64})

    /// Проверяет соответствие идентификатора вопроса ограничению ASCII `[A-Za-z0-9_-]{1,64}` (`AC-1`).
    public static func isValidQuestionKey(_ key: String) -> Bool {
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

    /// Проверяет непустоту словаря вопросов и валидность каждого ключа перед отправкой сетевого запроса.
    public static func validateQuestions(
        _ questions: [String: LLMDecisionQuestionPayload]
    ) throws(LLMRuntimeError) {
        guard !questions.isEmpty else {
            throw .networkFailure(message: ErrorMessages.emptyQuestions)
        }
        for key in questions.keys.sorted() {
            guard isValidQuestionKey(key) else {
                throw .networkFailure(
                    message: "\(ErrorMessages.invalidQuestionKeyPrefix)\(key)\(ErrorMessages.invalidQuestionKeySuffix)"
                )
            }
        }
    }

    /// Нормализует идентификатор модели для прямого API Google Gemini (снимая ведущий префикс `"models/"`, если он указан).
    public static func normalizedModelIdentifier(
        _ rawIdentifier: String,
        for dialect: LLMDecisionsDialectKind
    ) -> String {
        let trimmed = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard dialect == .googleGemini else {
            return trimmed
        }
        if trimmed.lowercased().hasPrefix(DecisionsAPITokens.modelsPrefix) {
            return String(trimmed.dropFirst(DecisionsAPITokens.modelsPrefix.count))
        }
        return trimmed
    }

    // MARK: - Кодирование тела запроса (encodeRequestBody)

    /// Сериализует `LLMDecisionsRequest` в канонический JSON `Data` с сортировкой ключей для выбранного диалекта (`AC-1`).
    public static func encodeRequestBody(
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
            ? DecisionsAPITokens.input
            : DecisionsAPITokens.state

        let body: [String: Any] = [
            DecisionsAPITokens.model: modelID,
            inputFieldKey: encodedInput,
            DecisionsAPITokens.questions: encodedQuestions
        ]

        return try LLMPromptCacheWirePolicy.serializeCanonicalJSON(body)
    }

    // MARK: - Декодирование ответа (decodeResponse)

    /// Декодирует JSON-ответ эндпоинта `Decisions API` в доменную структуру `LLMDecisionsResponse` с гарантией `outputTokens == 0` (`AC-1`).
    public static func decodeResponse(
        from data: Data,
        requestedQuestions: [String: LLMDecisionQuestionPayload] = [:],
        modelTitle: String = Self.defaultModelTitle
    ) throws(LLMRuntimeError) -> LLMDecisionsResponse {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw .networkFailure(message: ErrorMessages.invalidResponseJSON)
        }

        if let errorDict = json[ErrorMessages.errorKey] {
            let bodyString = String(data: data, encoding: .utf8) ?? ""
            let extracted = LLMHTTPErrorMapper.extractErrorMessage(from: bodyString) ?? ErrorMessages.unknownErrorFallback
            let statusCode = (errorDict as? [String: Any]).flatMap { intValue($0[ErrorMessages.codeKey]) }
                ?? LLMHTTPWireTokens.defaultServerErrorStatusCode
            throw LLMHTTPErrorMapper.mapStatusCodeToError(statusCode, modelTitle: modelTitle, message: extracted)
        }

        guard let rawAnswers = json[DecisionsAPITokens.answers] as? [String: Any] else {
            throw .networkFailure(message: ErrorMessages.missingAnswersField)
        }

        var parsedAnswers: [String: LLMDecisionAnswerPayload] = [:]
        for questionKey in rawAnswers.keys.sorted() {
            guard let rawEntry = rawAnswers[questionKey] else { continue }
            let requestedPayload = requestedQuestions[questionKey]
            guard let parsed = decodeAnswerEntry(
                rawEntry,
                requestedPayload: requestedPayload
            ) else {
                throw .networkFailure(
                    message: "\(ErrorMessages.invalidAnswerEntryPrefix)\(questionKey)\(ErrorMessages.invalidAnswerEntrySuffix)"
                )
            }
            parsedAnswers[questionKey] = parsed
        }

        let usageDict = (json[DecisionsAPITokens.usage] as? [String: Any])
            ?? (json[DecisionsAPITokens.usageMetadata] as? [String: Any])
        let usage = parseUsage(from: usageDict)

        return LLMDecisionsResponse(answers: parsedAnswers, usage: usage)
    }

    // MARK: - Приватные помощники кодирования и декодирования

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
                    DecisionsAPITokens.type: DecisionsAPITokens.text,
                    DecisionsAPITokens.text: content
                ]
            case let .image(mimeType, base64Data, resolution):
                var part: [String: Any] = [
                    DecisionsAPITokens.type: DecisionsAPITokens.image,
                    DecisionsAPITokens.mimeType: mimeType,
                    DecisionsAPITokens.data: base64Data
                ]
                if let cleanResolution = resolution?.trimmedNonEmpty {
                    part[DecisionsAPITokens.mediaResolution] = cleanResolution
                }
                return part
            }
        }
    }

    private enum ConfidenceTiers {
        static let truePrefix = "\nTrue when: "
        static let falsePrefix = "\nFalse when: "
        static let veryHigh = "very_high"
        static let high = "high"
        static let medium = "medium"
        static let low = "low"
        static let veryLow = "very_low"
        static let veryHighScore = 0.95
        static let highScore = 0.90
        static let mediumScore = 0.70
        static let lowScore = 0.40
        static let veryLowScore = 0.20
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
                    mergedInstructions += "\(ConfidenceTiers.truePrefix)\(trueDesc)"
                }
                if let falseDesc {
                    mergedInstructions += "\(ConfidenceTiers.falsePrefix)\(falseDesc)"
                }
                return [
                    DecisionsAPITokens.type: DecisionsAPITokens.noul,
                    DecisionsAPITokens.instructions: mergedInstructions
                ]
            }
            var dict: [String: Any] = [
                DecisionsAPITokens.type: DecisionsAPITokens.noul,
                DecisionsAPITokens.instructions: instructions
            ]
            if let trueDesc {
                dict[DecisionsAPITokens.trueDescription] = trueDesc
            }
            if let falseDesc {
                dict[DecisionsAPITokens.falseDescription] = falseDesc
            }
            return dict

        case let .choice(instructions, criteria):
            return [
                DecisionsAPITokens.type: DecisionsAPITokens.choice,
                DecisionsAPITokens.instructions: instructions,
                DecisionsAPITokens.criteria: criteria
            ]

        case let .score(instructions, criteria):
            return [
                DecisionsAPITokens.type: DecisionsAPITokens.score,
                DecisionsAPITokens.instructions: instructions,
                DecisionsAPITokens.criteria: criteria
            ]
        }
    }

    private static func decodeAnswerEntry(
        _ rawEntry: Any,
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> LLMDecisionAnswerPayload? {
        if let scalarProbability = doubleValue(rawEntry) {
            return .noul(probability: clampUnitInterval(scalarProbability), confidence: 1.0)
        }

        guard let dict = rawEntry as? [String: Any] else {
            return nil
        }

        let resolvedType = resolvePrimitiveType(from: dict, requestedPayload: requestedPayload)
        switch resolvedType {
        case DecisionsAPITokens.noul:
            return decodeNoulAnswer(from: dict)
        case DecisionsAPITokens.choice:
            return decodeChoiceAnswer(from: dict)
        case DecisionsAPITokens.score:
            return decodeScoreAnswer(from: dict, requestedPayload: requestedPayload)
        default:
            return nil
        }
    }

    private static func resolvePrimitiveType(
        from dict: [String: Any],
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> String {
        if let explicitType = (dict[DecisionsAPITokens.type] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
           [DecisionsAPITokens.noul, DecisionsAPITokens.choice, DecisionsAPITokens.score].contains(explicitType) {
            return explicitType
        }
        if let requestedType = requestedPayload?.primitiveType {
            return requestedType
        }
        if dict[DecisionsAPITokens.legend] != nil
            || dict[DecisionsAPITokens.expectedScore] != nil
            || dict[DecisionsAPITokens.expectedScoreCamel] != nil
            || dict[DecisionsAPITokens.score] != nil {
            return DecisionsAPITokens.score
        }
        if dict[DecisionsAPITokens.selected] != nil || dict[DecisionsAPITokens.choice] != nil {
            return DecisionsAPITokens.choice
        }
        if dict[DecisionsAPITokens.noul] != nil || dict[DecisionsAPITokens.probability] != nil {
            return DecisionsAPITokens.noul
        }
        if let probs = dict[DecisionsAPITokens.probabilities] as? [String: Any] {
            let loweredKeys = Set(probs.keys.map { $0.lowercased() })
            if loweredKeys == [DecisionsAPITokens.booleanTrueKey, DecisionsAPITokens.booleanFalseKey]
                || loweredKeys == [DecisionsAPITokens.booleanTrueKey] {
                return DecisionsAPITokens.noul
            }
            return DecisionsAPITokens.choice
        }
        return DecisionsAPITokens.noul
    }

    private static func decodeNoulAnswer(from dict: [String: Any]) -> LLMDecisionAnswerPayload? {
        if let nestedNoul = dict[DecisionsAPITokens.noul] as? [String: Any],
           let nestedDecoded = decodeNoulAnswer(from: nestedNoul) {
            return nestedDecoded
        }
        let probsDict = parseProbabilitiesMap(dict[DecisionsAPITokens.probabilities])
        let probability = doubleValue(dict[DecisionsAPITokens.noul])
            ?? doubleValue(dict[DecisionsAPITokens.probability])
            ?? probsDict[DecisionsAPITokens.booleanTrueKey]
            ?? doubleValue(dict[DecisionsAPITokens.booleanTrueKey])
            ?? doubleValue(dict[DecisionsAPITokens.value])
            ?? boolProbabilityFallback(dict[DecisionsAPITokens.noul])
            ?? boolProbabilityFallback(dict[DecisionsAPITokens.answer])

        guard let probability else {
            return nil
        }
        let clampedProb = clampUnitInterval(probability)
        let confidence = confidenceValue(
            dict[DecisionsAPITokens.confidence],
            fallback: max(clampedProb, 1.0 - clampedProb)
        )
        return .noul(probability: clampedProb, confidence: confidence)
    }

    private static func decodeChoiceAnswer(from dict: [String: Any]) -> LLMDecisionAnswerPayload? {
        if let nestedChoice = dict[DecisionsAPITokens.choice] as? [String: Any],
           let nestedDecoded = decodeChoiceAnswer(from: nestedChoice) {
            return nestedDecoded
        }
        let probs = parseProbabilitiesMap(dict[DecisionsAPITokens.probabilities])
        let explicitSelected = (dict[DecisionsAPITokens.selected] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsAPITokens.choice] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsAPITokens.answer] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsAPITokens.value] as? String)?.trimmedNonEmpty

        let selected: String? = explicitSelected ?? probs
            .sorted { lhs, rhs in
                if lhs.value != rhs.value {
                    return lhs.value > rhs.value
                }
                return lhs.key < rhs.key
            }
            .first?.key

        guard let selected else {
            return nil
        }
        let confidence = confidenceValue(
            dict[DecisionsAPITokens.confidence],
            fallback: probs[selected] ?? 1.0
        )
        return .choice(selected: selected, probabilities: probs, confidence: confidence)
    }

    private static func decodeScoreAnswer(
        from dict: [String: Any],
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> LLMDecisionAnswerPayload? {
        if let nestedScore = dict[DecisionsAPITokens.score] as? [String: Any],
           let nestedDecoded = decodeScoreAnswer(from: nestedScore, requestedPayload: requestedPayload) {
            return nestedDecoded
        }
        let probs = parseProbabilitiesMap(dict[DecisionsAPITokens.probabilities])
        let explicitExpected = doubleValue(dict[DecisionsAPITokens.expectedScore])
            ?? doubleValue(dict[DecisionsAPITokens.expectedScoreCamel])
            ?? doubleValue(dict[DecisionsAPITokens.score])
            ?? doubleValue(dict[DecisionsAPITokens.value])

        let computedExpected: Double? = if explicitExpected == nil, !probs.isEmpty {
            probs.reduce(0.0) { sum, entry in
                guard let index = Double(entry.key) else { return sum }
                return sum + (index * entry.value)
            }
        } else {
            explicitExpected
        }

        guard let expectedScore = computedExpected else {
            return nil
        }

        let legend = decodeScoreLegend(
            rawLegend: dict[DecisionsAPITokens.legend],
            requestedPayload: requestedPayload
        )
        let confidence = confidenceValue(
            dict[DecisionsAPITokens.confidence],
            fallback: probs.values.max() ?? 1.0
        )
        return .score(
            expectedScore: expectedScore,
            probabilities: probs,
            legend: legend,
            confidence: confidence
        )
    }

    private static func confidenceValue(_ rawValue: Any?, fallback: Double) -> Double {
        if let numeric = doubleValue(rawValue) {
            return clampUnitInterval(numeric)
        }
        if let label = (rawValue as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            switch label {
            case ConfidenceTiers.veryHigh: return ConfidenceTiers.veryHighScore
            case ConfidenceTiers.high: return ConfidenceTiers.highScore
            case ConfidenceTiers.medium: return ConfidenceTiers.mediumScore
            case ConfidenceTiers.low: return ConfidenceTiers.lowScore
            case ConfidenceTiers.veryLow: return ConfidenceTiers.veryLowScore
            default: break
            }
        }
        return clampUnitInterval(fallback)
    }

    private static func decodeScoreLegend(
        rawLegend: Any?,
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> [String] {
        if let arrayLegend = rawLegend as? [String] { return arrayLegend }
        if let rawArray = rawLegend as? [Any] {
            let converted = rawArray.compactMap { $0 as? String }
            if !converted.isEmpty { return converted }
        }
        if let dictLegend = rawLegend as? [String: Any] {
            return dictLegend
                .compactMap { key, value -> (index: Int, rawKey: String, label: String)? in
                    (value as? String).map { (Int(key) ?? Int.max, key, $0) }
                }
                .sorted { $0.index != $1.index ? $0.index < $1.index : $0.rawKey < $1.rawKey }
                .map(\.label)
        }
        if case let .score(_, criteria)? = requestedPayload { return criteria }
        return []
    }

    private static func parseProbabilitiesMap(_ rawValue: Any?) -> [String: Double] {
        if let dict = rawValue as? [String: Any] {
            return dict.reduce(into: [:]) { acc, entry in
                if let numeric = doubleValue(entry.value) { acc[entry.key] = clampUnitInterval(numeric) }
            }
        }
        if let array = rawValue as? [Any] {
            return array.enumerated().reduce(into: [:]) { acc, item in
                if let numeric = doubleValue(item.element) { acc[String(item.offset)] = clampUnitInterval(numeric) }
            }
        }
        return [:]
    }

    private static func parseUsage(from usageDict: [String: Any]?) -> LLMTokenUsage {
        guard let usageDict else { return .zero }
        let inputTokens = intValue(usageDict[DecisionsAPITokens.totalInputTokens])
            ?? intValue(usageDict[DecisionsAPITokens.promptTokens])
            ?? intValue(usageDict[DecisionsAPITokens.inputTokens])
            ?? intValue(usageDict[DecisionsAPITokens.promptTokenCountCamel])
            ?? 0
        let promptDetails = usageDict[DecisionsAPITokens.promptTokensDetails] as? [String: Any]
        let cacheRead = intValue(usageDict[DecisionsAPITokens.cacheReadInputTokens])
            ?? intValue(usageDict[DecisionsAPITokens.cachedTokens])
            ?? intValue(promptDetails?[DecisionsAPITokens.cachedTokens])
            ?? intValue(usageDict[DecisionsAPITokens.cachedContentTokenCount])
            ?? intValue(usageDict[DecisionsAPITokens.cachedContentTokenCountCamel])
            ?? 0
        return LLMTokenUsage(inputTokens: inputTokens, outputTokens: 0, cacheReadInputTokens: cacheRead)
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let doubleVal = number.doubleValue
            return doubleVal.isFinite ? doubleVal : nil
        }
        if let doubleVal = value as? Double { return doubleVal.isFinite ? doubleVal : nil }
        if let intVal = value as? Int { return Double(intVal) }
        if let str = value as? String, let parsed = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)), parsed.isFinite {
            return parsed
        }
        return nil
    }

    private static func boolProbabilityFallback(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue ? 1.0 : 0.0
        }
        if let boolVal = value as? Bool { return boolVal ? 1.0 : 0.0 }
        return nil
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { return number.intValue }
        return value as? Int
    }

    private static func clampUnitInterval(_ value: Double) -> Double {
        min(1.0, max(0.0, value))
    }
}

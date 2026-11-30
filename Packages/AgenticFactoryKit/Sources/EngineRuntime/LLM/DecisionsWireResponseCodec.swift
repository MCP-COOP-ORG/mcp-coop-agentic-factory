// ABOUTME: EngineRuntime/LLM/DecisionsWireResponseCodec.swift
// ROLE: Детерминированное декодирование калиброванных ответов noul/choice/score и метрик Decisions API (outputTokens == 0).
// BOUNDARIES: Чистое nonisolated-расширение DecisionsWireCodec; запрещены формирование запросов, сетевой I/O и зависимости от SwiftUI.
// CONTEXT: Парсит ответы URLSessionLLMDecisionsClient в доменные модели LLMDecisionsResponse для DecisionsChainExecutor и узлов принятия решений.

package import Domain
package import Foundation

package extension DecisionsWireCodec {
    /// Декодирует JSON-ответ эндпоинта `Decisions API` в `LLMDecisionsResponse` с инвариантом `outputTokens == 0`.
    static func decodeResponse(
        from data: Data,
        requestedQuestions: [String: LLMDecisionQuestionPayload] = [:],
        modelTitle: String = DecisionsWireTokens.defaultModelTitle
    ) throws(LLMRuntimeError) -> LLMDecisionsResponse {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw .networkFailure(message: DecisionsWireTokens.invalidResponseJSONError)
        }

        if let errorDict = json[DecisionsWireTokens.errorKey] {
            let bodyString = String(data: data, encoding: .utf8) ?? ""
            let extracted = LLMHTTPErrorMapper.extractErrorMessage(from: bodyString)
                ?? DecisionsWireTokens.unknownErrorFallback
            let statusCode = (errorDict as? [String: Any]).flatMap { intValue($0[DecisionsWireTokens.codeKey]) }
                ?? LLMHTTPWireTokens.defaultServerErrorStatusCode
            throw LLMHTTPErrorMapper.mapStatusCodeToError(statusCode, modelTitle: modelTitle, message: extracted)
        }

        guard let rawAnswers = json[DecisionsWireTokens.answers] as? [String: Any] else {
            throw .networkFailure(message: DecisionsWireTokens.missingAnswersFieldError)
        }

        var parsedAnswers: [String: LLMDecisionAnswerPayload] = [:]
        for questionKey in rawAnswers.keys.sorted() {
            guard let rawEntry = rawAnswers[questionKey] else { continue }
            let requestedPayload = requestedQuestions[questionKey]
            guard let parsed = decodeAnswerEntry(rawEntry, requestedPayload: requestedPayload) else {
                throw .networkFailure(
                    message: "\(DecisionsWireTokens.invalidAnswerEntryPrefix)\(questionKey)\(DecisionsWireTokens.invalidAnswerEntrySuffix)"
                )
            }
            parsedAnswers[questionKey] = parsed
        }

        let usageDict = (json[DecisionsWireTokens.usage] as? [String: Any])
            ?? (json[DecisionsWireTokens.usageMetadata] as? [String: Any])
        let usage = parseUsage(from: usageDict)

        return LLMDecisionsResponse(answers: parsedAnswers, usage: usage)
    }
}

private extension DecisionsWireCodec {
    enum ConfidenceTiers {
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
        static let unitMin = 0.0
        static let unitMax = 1.0
    }

    static func decodeAnswerEntry(
        _ rawEntry: Any,
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> LLMDecisionAnswerPayload? {
        if let scalarProbability = doubleValue(rawEntry) {
            return .noul(probability: clampUnitInterval(scalarProbability), confidence: ConfidenceTiers.unitMax)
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

    static func resolvePrimitiveType(
        from dict: [String: Any],
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> String {
        if let explicitType = (dict[DecisionsWireTokens.type] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
           [DecisionsAPITokens.noul, DecisionsAPITokens.choice, DecisionsAPITokens.score].contains(explicitType) {
            return explicitType
        }
        if let requestedType = requestedPayload?.primitiveType {
            return requestedType
        }
        if dict[DecisionsWireTokens.legend] != nil
            || dict[DecisionsWireTokens.expectedScore] != nil
            || dict[DecisionsWireTokens.expectedScoreCamel] != nil
            || dict[DecisionsAPITokens.score] != nil {
            return DecisionsAPITokens.score
        }
        if dict[DecisionsWireTokens.selected] != nil || dict[DecisionsAPITokens.choice] != nil {
            return DecisionsAPITokens.choice
        }
        if dict[DecisionsAPITokens.noul] != nil || dict[DecisionsWireTokens.probability] != nil {
            return DecisionsAPITokens.noul
        }
        if let probs = dict[DecisionsWireTokens.probabilities] as? [String: Any] {
            let loweredKeys = Set(probs.keys.map { $0.lowercased() })
            if loweredKeys == [DecisionsWireTokens.booleanTrueKey, DecisionsWireTokens.booleanFalseKey]
                || loweredKeys == [DecisionsWireTokens.booleanTrueKey] {
                return DecisionsAPITokens.noul
            }
            return DecisionsAPITokens.choice
        }
        return DecisionsAPITokens.noul
    }

    static func decodeNoulAnswer(from dict: [String: Any]) -> LLMDecisionAnswerPayload? {
        if let nestedNoul = dict[DecisionsAPITokens.noul] as? [String: Any],
           let nestedDecoded = decodeNoulAnswer(from: nestedNoul) {
            return nestedDecoded
        }
        let probsDict = parseProbabilitiesMap(dict[DecisionsWireTokens.probabilities])
        let probability = doubleValue(dict[DecisionsAPITokens.noul])
            ?? doubleValue(dict[DecisionsWireTokens.probability])
            ?? probsDict[DecisionsWireTokens.booleanTrueKey]
            ?? doubleValue(dict[DecisionsWireTokens.booleanTrueKey])
            ?? doubleValue(dict[DecisionsWireTokens.value])
            ?? boolProbabilityFallback(dict[DecisionsAPITokens.noul])
            ?? boolProbabilityFallback(dict[DecisionsWireTokens.answer])

        guard let probability else {
            return nil
        }
        let clampedProb = clampUnitInterval(probability)
        let confidence = confidenceValue(
            dict[DecisionsWireTokens.confidence],
            fallback: max(clampedProb, ConfidenceTiers.unitMax - clampedProb)
        )
        return .noul(probability: clampedProb, confidence: confidence)
    }

    static func decodeChoiceAnswer(from dict: [String: Any]) -> LLMDecisionAnswerPayload? {
        if let nestedChoice = dict[DecisionsAPITokens.choice] as? [String: Any],
           let nestedDecoded = decodeChoiceAnswer(from: nestedChoice) {
            return nestedDecoded
        }
        let probs = parseProbabilitiesMap(dict[DecisionsWireTokens.probabilities])
        let explicitSelected = (dict[DecisionsWireTokens.selected] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsAPITokens.choice] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsWireTokens.answer] as? String)?.trimmedNonEmpty
            ?? (dict[DecisionsWireTokens.value] as? String)?.trimmedNonEmpty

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
            dict[DecisionsWireTokens.confidence],
            fallback: probs[selected] ?? ConfidenceTiers.unitMax
        )
        return .choice(selected: selected, probabilities: probs, confidence: confidence)
    }

    static func decodeScoreAnswer(
        from dict: [String: Any],
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> LLMDecisionAnswerPayload? {
        if let nestedScore = dict[DecisionsAPITokens.score] as? [String: Any],
           let nestedDecoded = decodeScoreAnswer(from: nestedScore, requestedPayload: requestedPayload) {
            return nestedDecoded
        }
        let probs = parseProbabilitiesMap(dict[DecisionsWireTokens.probabilities])
        let explicitExpected = doubleValue(dict[DecisionsWireTokens.expectedScore])
            ?? doubleValue(dict[DecisionsWireTokens.expectedScoreCamel])
            ?? doubleValue(dict[DecisionsAPITokens.score])
            ?? doubleValue(dict[DecisionsWireTokens.value])

        let computedExpected: Double? = if explicitExpected == nil, !probs.isEmpty {
            probs.reduce(ConfidenceTiers.unitMin) { sum, entry in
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
            rawLegend: dict[DecisionsWireTokens.legend],
            requestedPayload: requestedPayload
        )
        let confidence = confidenceValue(
            dict[DecisionsWireTokens.confidence],
            fallback: probs.values.max() ?? ConfidenceTiers.unitMax
        )
        return .score(
            expectedScore: expectedScore,
            probabilities: probs,
            legend: legend,
            confidence: confidence
        )
    }

    static func confidenceValue(_ rawValue: Any?, fallback: Double) -> Double {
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

    static func decodeScoreLegend(
        rawLegend: Any?,
        requestedPayload: LLMDecisionQuestionPayload?
    ) -> [String] {
        if let arrayLegend = rawLegend as? [String] {
            return arrayLegend
        }
        if let rawArray = rawLegend as? [Any] {
            let converted = rawArray.compactMap { $0 as? String }
            if !converted.isEmpty {
                return converted
            }
        }
        if let dictLegend = rawLegend as? [String: Any] {
            return dictLegend
                .compactMap { key, value -> (index: Int, rawKey: String, label: String)? in
                    (value as? String).map { (Int(key) ?? Int.max, key, $0) }
                }
                .sorted { $0.index != $1.index ? $0.index < $1.index : $0.rawKey < $1.rawKey }
                .map(\.label)
        }
        if case let .score(_, criteria)? = requestedPayload {
            return criteria
        }
        return []
    }

    static func parseProbabilitiesMap(_ rawValue: Any?) -> [String: Double] {
        if let dict = rawValue as? [String: Any] {
            return dict.reduce(into: [:]) { acc, entry in
                if let numeric = doubleValue(entry.value) {
                    acc[entry.key] = clampUnitInterval(numeric)
                }
            }
        }
        if let array = rawValue as? [Any] {
            return array.enumerated().reduce(into: [:]) { acc, item in
                if let numeric = doubleValue(item.element) {
                    acc[String(item.offset)] = clampUnitInterval(numeric)
                }
            }
        }
        return [:]
    }

    static func parseUsage(from usageDict: [String: Any]?) -> LLMTokenUsage {
        guard let usageDict else { return .zero }
        let inputTokens = intValue(usageDict[DecisionsWireTokens.totalInputTokens])
            ?? intValue(usageDict[DecisionsWireTokens.promptTokens])
            ?? intValue(usageDict[DecisionsWireTokens.inputTokens])
            ?? intValue(usageDict[DecisionsWireTokens.promptTokenCountCamel])
            ?? 0
        let promptDetails = usageDict[DecisionsWireTokens.promptTokensDetails] as? [String: Any]
        let cacheRead = intValue(usageDict[DecisionsWireTokens.cacheReadInputTokens])
            ?? intValue(usageDict[DecisionsWireTokens.cachedTokens])
            ?? intValue(promptDetails?[DecisionsWireTokens.cachedTokens])
            ?? intValue(usageDict[DecisionsWireTokens.cachedContentTokenCount])
            ?? intValue(usageDict[DecisionsWireTokens.cachedContentTokenCountCamel])
            ?? 0
        return LLMTokenUsage(inputTokens: inputTokens, outputTokens: 0, cacheReadInputTokens: cacheRead)
    }

    static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let doubleVal = number.doubleValue
            return doubleVal.isFinite ? doubleVal : nil
        }
        if let doubleVal = value as? Double {
            return doubleVal.isFinite ? doubleVal : nil
        }
        if let intVal = value as? Int {
            return Double(intVal)
        }
        if let str = value as? String,
           let parsed = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)),
           parsed.isFinite {
            return parsed
        }
        return nil
    }

    static func boolProbabilityFallback(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue ? ConfidenceTiers.unitMax : ConfidenceTiers.unitMin
        }
        if let boolVal = value as? Bool {
            return boolVal ? ConfidenceTiers.unitMax : ConfidenceTiers.unitMin
        }
        return nil
    }

    static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            return number.intValue
        }
        return value as? Int
    }

    static func clampUnitInterval(_ value: Double) -> Double {
        min(ConfidenceTiers.unitMax, max(ConfidenceTiers.unitMin, value))
    }
}

// ABOUTME: EngineRuntime/Evaluation/EvalJudgeGrader.swift
// ROLE: Офлайн-грейдер бинарной рубрики LLM-as-a-Judge с защитой от self-judge и парсингом строгого JSON.
// BOUNDARIES: Чистая nonisolated Sendable-структура без сетевого, дискового I/O и UI-зависимостей.
// CONTEXT: Формирует промпты бинарной рубрики (0/1) и декодирует вердикты модели-судьи для EvalCLI и тестов.

package import Domain
package import Foundation

/// Типизированные ошибки валидации и разбора ответа модели-судьи в контуре LLM-as-a-Judge.
package enum EvalJudgeError: Error, LocalizedError, Sendable, Equatable {
    case missingJudgeModel
    case selfJudgeForbidden
    case invalidJudgeJSON(String)

    package var errorDescription: String? {
        switch self {
        case .missingJudgeModel:
            "Explicit judge model is required (--judge <model_id>)."
        case .selfJudgeForbidden:
            "Judge model cannot match candidate model unless --allow-self-judge is set."
        case let .invalidJudgeJSON(reason):
            "Invalid judge rubric JSON: \(reason)"
        }
    }
}

/// Детерминированный грейдер бинарных рубрик (`0`/`1`) для независимой модели-судьи.
package struct EvalJudgeGrader: Sendable {
    private enum Tokens {
        static let jsonFencePrefix = "```json"
        static let genericFencePrefix = "```"
        static let missingCriterionRationale = "Missing criterion in judge response"
        static let invalidUTF8Reason = "Judge response is not valid UTF-8."
        static let passScore = 1
        static let failScore = 0
        static let requiredLabel = "required"
        static let optionalLabel = "optional"
        static let schemaInstruction =
            #"Return ONLY strict JSON matching {"criteria":[{"id":"...","score":0|1,"rationale":"..."}]}."#
    }

    private struct JudgeCriterionItem: Decodable {
        let id: String
        let score: Int
        let rationale: String
    }

    private struct JudgeResponsePayload: Decodable {
        let criteria: [JudgeCriterionItem]
    }

    package init() {}

    /// Проверяет, что указана отдельная модель-судья и при `!allowSelfJudge` она не совпадает с кандидатом.
    package func validateJudgeSelection(
        candidateModel: String,
        judgeModel: String?,
        allowSelfJudge: Bool
    ) throws(EvalJudgeError) -> String {
        guard let trimmedJudge = judgeModel?.trimmedNonEmpty else {
            throw .missingJudgeModel
        }
        let trimmedCandidate = candidateModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !allowSelfJudge, trimmedJudge.lowercased() == trimmedCandidate.lowercased() {
            throw .selfJudgeForbidden
        }
        return trimmedJudge
    }

    /// Строит детерминированный промпт для бинарной оценки каждого критерия рубрики в строгом JSON.
    package func buildBinaryRubricPrompt(
        casePrompt: String,
        traceSummary: String,
        criteria: [EvalRubricCriterion]
    ) -> String {
        let criteriaLines = criteria.map { criterion in
            let weight = criterion.required ? Tokens.requiredLabel : Tokens.optionalLabel
            return "- [\(criterion.id)] (\(weight)) \(criterion.title): \(criterion.question)"
        }.joined(separator: "\n")

        return """
        You are an impartial code-agent evaluation judge.
        Evaluate each binary criterion strictly as 1 (pass) or 0 (fail).
        \(Tokens.schemaInstruction)

        Task Prompt:
        \(casePrompt)

        Agent Trace Summary:
        \(traceSummary)

        Rubric Criteria:
        \(criteriaLines)
        """
    }

    /// Разбирает сырой JSON-ответ судьи (включая markdown-ограждения ```json) и вычисляет `EvalJudgeVerdict`.
    package func gradeOffline(
        caseID: String,
        judgeModelIdentifier: String,
        criteria: [EvalRubricCriterion],
        rawJSON: String
    ) throws(EvalJudgeError) -> EvalJudgeVerdict {
        let cleanedJSON = stripMarkdownCodeFences(from: rawJSON)
        guard let data = cleanedJSON.data(using: .utf8) else {
            throw .invalidJudgeJSON(Tokens.invalidUTF8Reason)
        }

        let payload: JudgeResponsePayload
        do {
            payload = try JSONDecoder().decode(JudgeResponsePayload.self, from: data)
        } catch {
            throw .invalidJudgeJSON(error.localizedDescription)
        }

        for item in payload.criteria where item.score != Tokens.failScore && item.score != Tokens.passScore {
            throw .invalidJudgeJSON("Criterion '\(item.id)' score must be 0 or 1, got \(item.score).")
        }

        let itemsByID = Dictionary(
            payload.criteria.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )

        let results: [EvalRubricCriterionResult] = criteria.map { criterion in
            guard let item = itemsByID[criterion.id] else {
                return EvalRubricCriterionResult(
                    id: criterion.id,
                    passed: false,
                    rationale: Tokens.missingCriterionRationale
                )
            }
            return EvalRubricCriterionResult(
                id: criterion.id,
                passed: item.score == Tokens.passScore,
                rationale: item.rationale
            )
        }

        let passedCount = results.filter(\.passed).count
        let rubricScore = criteria.isEmpty ? 0.0 : Double(passedCount) / Double(criteria.count)
        let allRequiredPassed = zip(criteria, results).allSatisfy { criterion, result in
            !criterion.required || result.passed
        }

        return EvalJudgeVerdict(
            caseID: caseID,
            judgeModelIdentifier: judgeModelIdentifier,
            rubricScore: rubricScore,
            passed: !criteria.isEmpty && allRequiredPassed,
            criteria: results
        )
    }

    /// Преобразует `EvalJudgeVerdict` в унифицированный `EvalCaseOutcome` для сводного отчёта `EvalRunReport`.
    package func toCaseOutcome(
        title: String,
        verdict: EvalJudgeVerdict,
        totalTokens: Int = 0,
        latencyMs: Int = 0
    ) -> EvalCaseOutcome {
        let failureReasons: [String] = verdict.passed
            ? []
            : verdict.criteria
            .filter { !$0.passed }
            .map { "\($0.id): \($0.rationale)" }
        return EvalCaseOutcome(
            id: verdict.caseID,
            title: title,
            passed: verdict.passed,
            stepCount: verdict.criteria.count,
            totalTokens: max(0, totalTokens),
            latencyMs: latencyMs,
            failureReasons: failureReasons
        )
    }

    private func stripMarkdownCodeFences(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(Tokens.genericFencePrefix) else {
            return trimmed
        }
        var lines = trimmed.components(separatedBy: .newlines)
        if let first = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines),
           first.lowercased().hasPrefix(Tokens.jsonFencePrefix) || first.hasPrefix(Tokens.genericFencePrefix) {
            lines.removeFirst()
        }
        if let last = lines.last?.trimmingCharacters(in: .whitespacesAndNewlines),
           last == Tokens.genericFencePrefix {
            lines.removeLast()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

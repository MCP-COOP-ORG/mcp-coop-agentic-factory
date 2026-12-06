// ABOUTME: EngineRuntime/Evaluation/EvalBaselineComparator.swift
// ROLE: Детерминированный компаратор baseline и candidate отчётов EvalRunReport для выявления регрессий и улучшений.
// BOUNDARIES: Чистая nonisolated Sendable-структура без I/O и UI-зависимостей; запрещены public-символы.
// CONTEXT: Вычисляет EvalBaselineDiff (passAt1Delta, fixed/regressed кейсы, tokenDelta и вердикт) для EvalCLI.

package import Domain
import Foundation

/// Компаратор сводных отчётов `EvalRunReport` для A/B-сравнения моделей и контроля регрессий.
package struct EvalBaselineComparator: Sendable {
    private enum Thresholds {
        static let deltaEpsilon: Double = 0.001
    }

    package init() {}

    /// Сравнивает отчёт-кандидат с эталонным baseline и возвращает структурированный `EvalBaselineDiff`.
    package func compare(baseline: EvalRunReport, candidate: EvalRunReport) -> EvalBaselineDiff {
        let baselineStatusByID = aggregatePassByCaseID(baseline.cases)
        let candidateStatusByID = aggregatePassByCaseID(candidate.cases)

        let sharedIDs = Set(baselineStatusByID.keys)
            .intersection(candidateStatusByID.keys)
            .sorted()

        var fixedCaseIDs: [String] = []
        var regressedCaseIDs: [String] = []
        for caseID in sharedIDs {
            let wasPassed = baselineStatusByID[caseID] ?? false
            let isPassed = candidateStatusByID[caseID] ?? false
            if !wasPassed, isPassed {
                fixedCaseIDs.append(caseID)
            } else if wasPassed, !isPassed {
                regressedCaseIDs.append(caseID)
            }
        }

        let passAt1Delta = candidate.passAt1 - baseline.passAt1
        let tokenDelta = candidate.totalTokens - baseline.totalTokens
        let verdict: EvalBaselineVerdict =
            if !regressedCaseIDs.isEmpty || passAt1Delta < -Thresholds.deltaEpsilon {
                .regression
            } else if !fixedCaseIDs.isEmpty || passAt1Delta > Thresholds.deltaEpsilon {
                .improved
            } else {
                .neutral
            }

        return EvalBaselineDiff(
            baselineModel: baseline.modelIdentifier,
            candidateModel: candidate.modelIdentifier,
            passAt1Delta: passAt1Delta,
            fixedCaseIDs: fixedCaseIDs,
            regressedCaseIDs: regressedCaseIDs,
            tokenDelta: tokenDelta,
            verdict: verdict
        )
    }

    private func aggregatePassByCaseID(_ outcomes: [EvalCaseOutcome]) -> [String: Bool] {
        Dictionary(grouping: outcomes, by: \.id).mapValues { runs in
            !runs.isEmpty && runs.allSatisfy(\.passed)
        }
    }
}

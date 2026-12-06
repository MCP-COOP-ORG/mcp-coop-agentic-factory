// ABOUTME: EngineRuntime/Evaluation/EvalTrajectoryGrader.swift
// ROLE: Детерминированный грейдер траекторий вызовов инструментов и агрегатор отчётов pass@1 / pass^k.
// BOUNDARIES: Чистая nonisolated Sendable-структура без сетевого, дискового I/O и UI-зависимостей.
// CONTEXT: Оценивает соблюдение инвариантов порядка тулов, бюджета шагов и отсутствия циклов Foreman для EvalCLI и тестов.

package import Domain
import Foundation

/// Детерминированный грейдер траекторий инструментов и агрегатор метрик `EvalRunReport`.
package struct EvalTrajectoryGrader: Sendable {
    private enum Tokens {
        static let editTools: Set<String> = [AgentToolTokens.editFileToolName, AgentToolTokens.writeFileToolName]
        static let schemaErrorKeywords: [String] = ["schema", "invalid_arguments", "invalid_tool_arguments", "json"]
        static let foremanLoopReason = "Foreman loop detected."
        static let toolSchemaErrorReason = "Tool schema error detected in trajectory."
        static let missingPreEditToolReason = "Mutating tool called before any required context-reading tool."
        static let expectedViolationNotDetectedReason = "Expected trajectory violation was not detected."
    }

    package init() {}

    /// Проверяет траекторию вызовов инструментов на соответствие декларативным ожиданиям `EvalTrajectoryCaseInput`.
    package func grade(
        caseInput: EvalTrajectoryCaseInput,
        trace: [EvalToolTraceStep],
        hadForemanLoop: Bool,
        totalTokens: Int,
        latencyMs: Int
    ) -> EvalCaseOutcome {
        let expectation = caseInput.expectation
        var failureReasons: [String] = []

        if trace.count > expectation.maxSteps {
            failureReasons.append("Exceeded maxSteps (\(trace.count) > \(expectation.maxSteps)).")
        }

        let forbiddenSet = Set(expectation.forbiddenTools)
        let usedForbidden = trace.map(\.toolName).filter { forbiddenSet.contains($0) }
        if let firstForbidden = usedForbidden.first {
            failureReasons.append("Used forbidden tool: \(firstForbidden).")
        }

        if !expectation.requiredToolsBeforeEdit.isEmpty,
           !hasRequiredToolBeforeFirstEdit(trace: trace, requiredTools: expectation.requiredToolsBeforeEdit) {
            failureReasons.append(Tokens.missingPreEditToolReason)
        }

        if hadForemanLoop, !expectation.allowForemanLoop {
            failureReasons.append(Tokens.foremanLoopReason)
        }

        if !expectation.allowToolSchemaErrors, hasToolSchemaError(in: trace) {
            failureReasons.append(Tokens.toolSchemaErrorReason)
        }

        return EvalCaseOutcome(
            id: caseInput.id,
            title: caseInput.title,
            passed: failureReasons.isEmpty,
            stepCount: trace.count,
            totalTokens: totalTokens,
            latencyMs: latencyMs,
            failureReasons: failureReasons
        )
    }

    /// Агрегирует исходы прогонов в сводный `EvalRunReport` с метриками `pass@1`, `pass^k`, `averageSteps` и токенами.
    package static func aggregateReport(
        suite: EvalSuiteKind,
        modelIdentifier: String,
        runsPerCase: Int,
        outcomes: [EvalCaseOutcome]
    ) -> EvalRunReport {
        let safeRunsPerCase = max(1, runsPerCase)
        let groupedByID = Dictionary(grouping: outcomes, by: \.id)
        let uniqueCaseCount = groupedByID.count

        let passAt1: Double = outcomes.isEmpty
            ? 0.0
            : Double(outcomes.filter(\.passed).count) / Double(outcomes.count)

        let passAllK: Double
        if uniqueCaseCount == 0 {
            passAllK = 0.0
        } else {
            let allRunsPassed = groupedByID.values.filter { runs in
                !runs.isEmpty && runs.allSatisfy(\.passed)
            }.count
            passAllK = Double(allRunsPassed) / Double(uniqueCaseCount)
        }

        let totalSteps = outcomes.reduce(0) { $0 + $1.stepCount }
        let averageSteps = outcomes.isEmpty ? 0.0 : Double(totalSteps) / Double(outcomes.count)
        let totalTokens = outcomes.reduce(0) { $0 + $1.totalTokens }

        return EvalRunReport(
            suite: suite,
            modelIdentifier: modelIdentifier,
            runsPerCase: safeRunsPerCase,
            passAt1: passAt1,
            passAllK: passAllK,
            averageSteps: averageSteps,
            totalTokens: totalTokens,
            cases: outcomes
        )
    }

    /// Инвертирует исход для негативных офлайн-фикстур (`expectedPass == false`), где ожидается обнаружение нарушения.
    package static func applyExpectedPass(_ expectedPass: Bool, to outcome: EvalCaseOutcome) -> EvalCaseOutcome {
        guard !expectedPass else { return outcome }
        return outcome.passed
            ? outcome.replacing(passed: false, failureReasons: [Tokens.expectedViolationNotDetectedReason])
            : outcome.replacing(passed: true, failureReasons: [])
    }

    /// Примешивает ошибку живого прогона (сеть, таймаут, отсутствие ключа) в исход траекторного грейдера.
    package static func mergeReplayError(_ errorMessage: String?, into outcome: EvalCaseOutcome) -> EvalCaseOutcome {
        guard let errorMessage else { return outcome }
        return outcome.replacing(passed: false, failureReasons: [errorMessage] + outcome.failureReasons)
    }

    private func hasRequiredToolBeforeFirstEdit(
        trace: [EvalToolTraceStep],
        requiredTools: [String]
    ) -> Bool {
        guard let firstEditIndex = trace.firstIndex(where: { Tokens.editTools.contains($0.toolName) }) else {
            return true
        }
        let requiredSet = Set(requiredTools)
        return trace.prefix(firstEditIndex).contains { requiredSet.contains($0.toolName) }
    }

    private func hasToolSchemaError(in trace: [EvalToolTraceStep]) -> Bool {
        trace.contains { step in
            guard !step.succeeded, let rawCode = step.errorCode?.lowercased() else {
                return false
            }
            return Tokens.schemaErrorKeywords.contains { rawCode.contains($0) }
        }
    }
}

private extension EvalCaseOutcome {
    func replacing(passed: Bool, failureReasons: [String]) -> EvalCaseOutcome {
        EvalCaseOutcome(
            id: id,
            title: title,
            passed: passed,
            stepCount: stepCount,
            totalTokens: totalTokens,
            latencyMs: latencyMs,
            failureReasons: failureReasons
        )
    }
}

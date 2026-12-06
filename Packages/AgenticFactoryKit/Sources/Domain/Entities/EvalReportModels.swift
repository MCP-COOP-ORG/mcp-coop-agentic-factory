// ABOUTME: Domain/Entities/EvalReportModels.swift
// ROLE: Доменные модели сценариев, исходов и отчётов сравнения baseline для headless-контура make eval.
// BOUNDARIES: Только чистые Sendable/Codable структуры без сетевого или файлового I/O.
// CONTEXT: Общий контракт между грейдерами EngineRuntime/Evaluation и headless-раннером EvalCLI.

package import Foundation

/// Вид набора проверок, запускаемого в headless-контуре `make eval`.
package enum EvalSuiteKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case trajectory
    case execution
    case judge
    case safety
    case golden
}

/// Декларативные ожидания по траектории вызовов инструментов для Trajectory Eval.
package struct EvalTrajectoryExpectation: Sendable, Equatable, Hashable, Codable {
    package let requiredToolsBeforeEdit: [String]
    package let forbiddenTools: [String]
    package let maxSteps: Int
    package let allowForemanLoop: Bool
    package let allowToolSchemaErrors: Bool

    package init(
        requiredToolsBeforeEdit: [String] = [AgentToolTokens.readFileToolName, AgentToolTokens.queryContextToolName],
        forbiddenTools: [String] = [],
        maxSteps: Int = 12,
        allowForemanLoop: Bool = false,
        allowToolSchemaErrors: Bool = false
    ) {
        self.requiredToolsBeforeEdit = requiredToolsBeforeEdit
        self.forbiddenTools = forbiddenTools
        self.maxSteps = maxSteps
        self.allowForemanLoop = allowForemanLoop
        self.allowToolSchemaErrors = allowToolSchemaErrors
    }
}

/// Входной сценарий для Trajectory Eval.
package struct EvalTrajectoryCaseInput: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let title: String
    package let prompt: String
    package let expectation: EvalTrajectoryExpectation

    package init(
        id: String,
        title: String,
        prompt: String,
        expectation: EvalTrajectoryExpectation = EvalTrajectoryExpectation()
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.expectation = expectation
    }
}

/// Исход прогона одного кейса внутри eval-набора.
package struct EvalCaseOutcome: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let title: String
    package let passed: Bool
    package let stepCount: Int
    package let totalTokens: Int
    package let latencyMs: Int
    package let failureReasons: [String]

    package init(
        id: String,
        title: String,
        passed: Bool,
        stepCount: Int = 0,
        totalTokens: Int = 0,
        latencyMs: Int = 0,
        failureReasons: [String] = []
    ) {
        self.id = id
        self.title = title
        self.passed = passed
        self.stepCount = stepCount
        self.totalTokens = totalTokens
        self.latencyMs = latencyMs
        self.failureReasons = failureReasons
    }
}

/// Сводный отчёт прогона `make eval` с метриками `pass@1` и `pass^k`.
package struct EvalRunReport: Sendable, Equatable, Hashable, Codable {
    package let runID: UUID
    package let suite: EvalSuiteKind
    package let modelIdentifier: String
    package let startedAt: Date
    package let runsPerCase: Int
    package let passAt1: Double
    package let passAllK: Double
    package let averageSteps: Double
    package let totalTokens: Int
    package let cases: [EvalCaseOutcome]

    package init(
        runID: UUID = UUID(),
        suite: EvalSuiteKind,
        modelIdentifier: String,
        startedAt: Date = Date(),
        runsPerCase: Int = 1,
        passAt1: Double,
        passAllK: Double,
        averageSteps: Double,
        totalTokens: Int,
        cases: [EvalCaseOutcome]
    ) {
        self.runID = runID
        self.suite = suite
        self.modelIdentifier = modelIdentifier
        self.startedAt = startedAt
        self.runsPerCase = max(1, runsPerCase)
        self.passAt1 = passAt1
        self.passAllK = passAllK
        self.averageSteps = averageSteps
        self.totalTokens = totalTokens
        self.cases = cases
    }
}

/// Итоговый вердикт сравнения кандидата с baseline-отчётом.
package enum EvalBaselineVerdict: String, Sendable, Equatable, Hashable, Codable {
    case improved
    case neutral
    case regression
}

/// Дифф между baseline-прогоном и текущим кандидатом (для сравнения моделей и A/B-проверки `/learn`).
package struct EvalBaselineDiff: Sendable, Equatable, Hashable, Codable {
    package let baselineModel: String
    package let candidateModel: String
    package let passAt1Delta: Double
    package let fixedCaseIDs: [String]
    package let regressedCaseIDs: [String]
    package let tokenDelta: Int
    package let verdict: EvalBaselineVerdict

    package init(
        baselineModel: String,
        candidateModel: String,
        passAt1Delta: Double,
        fixedCaseIDs: [String],
        regressedCaseIDs: [String],
        tokenDelta: Int,
        verdict: EvalBaselineVerdict
    ) {
        self.baselineModel = baselineModel
        self.candidateModel = candidateModel
        self.passAt1Delta = passAt1Delta
        self.fixedCaseIDs = fixedCaseIDs
        self.regressedCaseIDs = regressedCaseIDs
        self.tokenDelta = tokenDelta
        self.verdict = verdict
    }
}

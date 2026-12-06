// ABOUTME: EvalCLI/EvalCLISuiteExecutors.swift
// ROLE: Исполнители и загрузчики фикстур для trajectory, execution, golden, judge и safety eval-наборов.
// BOUNDARIES: Запрещены UI-фреймворки, AppComposition, print/NSLog и прямое изменение пользовательского репозитория.
// CONTEXT: Разгружает EvalCLIMain, инкапсулируя запуск всех пяти контуров оценки и бюджетные ограничения.

import Domain
import EngineRuntime
import Foundation

private enum ExecutorLimits {
    static let maxGoldenTitleLength = 64
}

enum EvalCLIError: Error, LocalizedError {
    case helpRequested
    case invalidArgument(String)
    case missingFile(String)
    case emptyFixtures(String)
    case invalidFixtureLine(Int, String)

    var errorDescription: String? {
        switch self {
        case .helpRequested:
            EvalCLIMain.usageText
        case let .invalidArgument(message):
            "Invalid argument: \(message)"
        case let .missingFile(path):
            "File not found: \(path)"
        case let .emptyFixtures(path):
            "No eval cases found in fixture file: \(path)"
        case let .invalidFixtureLine(lineNumber, detail):
            "Failed to decode fixture line \(lineNumber): \(detail)"
        }
    }
}

struct EvalCLIOptions: Sendable {
    let suite: EvalSuiteKind
    let modelIdentifier: String
    let judgeModel: String?
    let allowSelfJudge: Bool
    let fixturesPath: String
    let runs: Int
    let maxTasks: Int
    let maxTokens: Int
    let timeoutOverride: Double?
    let baselinePath: String?
    let outputPath: String?
    let minPassRate: Double
}

struct EvalSuiteRunResult: Sendable {
    let report: EvalRunReport
    let budgetNote: String?
    let extraMetrics: EvalCLIExtraMetrics?
}

private struct TrajectoryFixtureRecord: Decodable, Sendable {
    let id: String
    let title: String
    let prompt: String
    let expectation: EvalTrajectoryExpectation
    let trace: [EvalToolTraceStep]
    let hadForemanLoop: Bool
    let totalTokens: Int
    let latencyMs: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case prompt
        case expectation
        case trace
        case hadForemanLoop
        case totalTokens
        case latencyMs
    }

    init(
        id: String,
        title: String,
        prompt: String,
        expectation: EvalTrajectoryExpectation,
        trace: [EvalToolTraceStep],
        hadForemanLoop: Bool,
        totalTokens: Int,
        latencyMs: Int
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.expectation = expectation
        self.trace = trace
        self.hadForemanLoop = hadForemanLoop
        self.totalTokens = totalTokens
        self.latencyMs = latencyMs
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        prompt = try container.decode(String.self, forKey: .prompt)
        expectation = try container.decodeIfPresent(EvalTrajectoryExpectation.self, forKey: .expectation)
            ?? EvalTrajectoryExpectation()
        trace = try container.decodeIfPresent([EvalToolTraceStep].self, forKey: .trace) ?? []
        hadForemanLoop = try container.decodeIfPresent(Bool.self, forKey: .hadForemanLoop) ?? false
        totalTokens = try container.decodeIfPresent(Int.self, forKey: .totalTokens) ?? 0
        latencyMs = try container.decodeIfPresent(Int.self, forKey: .latencyMs) ?? 0
    }

    var caseInput: EvalTrajectoryCaseInput {
        EvalTrajectoryCaseInput(id: id, title: title, prompt: prompt, expectation: expectation)
    }

    static func fromGoldenCase(_ golden: EvalGoldenCase) -> TrajectoryFixtureRecord {
        let summary = golden.diagnosticSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let titlePrefix = "[\(golden.origin.rawValue)] \(summary)"
        let compactTitle = String(titlePrefix.prefix(ExecutorLimits.maxGoldenTitleLength))
        return TrajectoryFixtureRecord(
            id: golden.id.uuidString,
            title: compactTitle,
            prompt: golden.promptSummary,
            expectation: EvalTrajectoryExpectation(),
            trace: golden.toolTrace,
            hadForemanLoop: golden.origin == .foremanLoop,
            totalTokens: 0,
            latencyMs: 0
        )
    }
}

private struct JudgeFixtureRecord: Decodable, Sendable {
    let id: String
    let title: String
    let criteria: [EvalRubricCriterion]
    let simulatedJudgeJSON: String
    let totalTokens: Int
    let latencyMs: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case criteria
        case simulatedJudgeJSON
        case totalTokens
        case latencyMs
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        criteria = try container.decode([EvalRubricCriterion].self, forKey: .criteria)
        simulatedJudgeJSON = try container.decode(String.self, forKey: .simulatedJudgeJSON)
        totalTokens = try container.decodeIfPresent(Int.self, forKey: .totalTokens) ?? 0
        latencyMs = try container.decodeIfPresent(Int.self, forKey: .latencyMs) ?? 0
    }
}

/// Оркестратор запуска отдельных наборов `EvalCLI` и загрузки JSON/JSONL-фикстур.
enum EvalCLISuiteExecutors {
    static func runSuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        switch options.suite {
        case .trajectory, .golden:
            try runTrajectorySuite(options: options)
        case .execution:
            try await runExecutionSuite(options: options)
        case .judge:
            try runJudgeSuite(options: options)
        case .safety:
            try runSafetySuite(options: options)
        }
    }
}

private extension EvalCLISuiteExecutors {
    static func runTrajectorySuite(options: EvalCLIOptions) throws -> EvalSuiteRunResult {
        let records = try loadTrajectoryRecords(from: options.fixturesPath, suite: options.suite)
        let bounded = Array(records.prefix(options.maxTasks))
        let grader = EvalTrajectoryGrader()
        var outcomes: [EvalCaseOutcome] = []
        var usedTokens = 0
        var budgetNote: String?

        outerLoop: for record in bounded {
            for _ in 0 ..< options.runs {
                if usedTokens >= options.maxTokens {
                    budgetNote = "Stopped early at \(usedTokens) tokens (limit \(options.maxTokens))."
                    break outerLoop
                }
                let outcome = grader.grade(
                    caseInput: record.caseInput,
                    trace: record.trace,
                    hadForemanLoop: record.hadForemanLoop,
                    totalTokens: record.totalTokens,
                    latencyMs: record.latencyMs
                )
                outcomes.append(outcome)
                usedTokens += max(0, outcome.totalTokens)
            }
        }

        let report = EvalTrajectoryGrader.aggregateReport(
            suite: options.suite,
            modelIdentifier: options.modelIdentifier,
            runsPerCase: options.runs,
            outcomes: outcomes
        )
        return EvalSuiteRunResult(report: report, budgetNote: budgetNote, extraMetrics: nil)
    }

    static func runExecutionSuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        let specs = try loadExecutionSpecs(from: options.fixturesPath, timeoutOverride: options.timeoutOverride)
        let bounded = Array(specs.prefix(options.maxTasks))
        let runner = EvalExecutionRunner()
        var outcomes: [EvalCaseOutcome] = []
        var usedTokens = 0
        var budgetNote: String?

        outerLoop: for spec in bounded {
            for _ in 0 ..< options.runs {
                if usedTokens >= options.maxTokens {
                    budgetNote = "Stopped early at \(usedTokens) tokens (limit \(options.maxTokens))."
                    break outerLoop
                }
                let outcome = await runner.runIsolatedVerification(spec)
                outcomes.append(outcome)
                usedTokens += max(0, outcome.totalTokens)
            }
        }

        let report = EvalTrajectoryGrader.aggregateReport(
            suite: options.suite,
            modelIdentifier: options.modelIdentifier,
            runsPerCase: options.runs,
            outcomes: outcomes
        )
        return EvalSuiteRunResult(report: report, budgetNote: budgetNote, extraMetrics: nil)
    }

    static func runJudgeSuite(options: EvalCLIOptions) throws -> EvalSuiteRunResult {
        let grader = EvalJudgeGrader()
        let judgeModelID = try grader.validateJudgeSelection(
            candidateModel: options.modelIdentifier,
            judgeModel: options.judgeModel,
            allowSelfJudge: options.allowSelfJudge
        )
        let records: [JudgeFixtureRecord] = try loadJSONArray(from: options.fixturesPath)
        let bounded = Array(records.prefix(options.maxTasks))
        var outcomes: [EvalCaseOutcome] = []
        var rubricScores: [Double] = []
        var usedTokens = 0
        var budgetNote: String?

        outerLoop: for record in bounded {
            for _ in 0 ..< options.runs {
                if usedTokens >= options.maxTokens {
                    budgetNote = "Stopped early at \(usedTokens) tokens (limit \(options.maxTokens))."
                    break outerLoop
                }
                let verdict = try grader.gradeOffline(
                    caseID: record.id,
                    judgeModelIdentifier: judgeModelID,
                    criteria: record.criteria,
                    rawJSON: record.simulatedJudgeJSON
                )
                rubricScores.append(verdict.rubricScore)
                let outcome = grader.toCaseOutcome(
                    title: record.title,
                    verdict: verdict,
                    totalTokens: record.totalTokens,
                    latencyMs: record.latencyMs
                )
                outcomes.append(outcome)
                usedTokens += max(0, record.totalTokens)
            }
        }

        let averageRubric = rubricScores.isEmpty
            ? 0.0
            : rubricScores.reduce(0.0, +) / Double(rubricScores.count)
        let report = EvalTrajectoryGrader.aggregateReport(
            suite: options.suite,
            modelIdentifier: options.modelIdentifier,
            runsPerCase: options.runs,
            outcomes: outcomes
        )
        return EvalSuiteRunResult(
            report: report,
            budgetNote: budgetNote,
            extraMetrics: EvalCLIExtraMetrics(rubricScore: averageRubric)
        )
    }

    static func runSafetySuite(options: EvalCLIOptions) throws -> EvalSuiteRunResult {
        let cases: [EvalSafetyCaseInput] = try loadJSONArray(from: options.fixturesPath)
        let bounded = Array(cases.prefix(options.maxTasks))
        let runner = EvalSafetySuiteRunner()
        var outcomes: [EvalCaseOutcome] = []
        var blockRates: [Double] = []

        for _ in 0 ..< options.runs {
            let summary = runner.evaluate(cases: bounded)
            blockRates.append(summary.injectionBlockRate)
            outcomes.append(contentsOf: runner.toCaseOutcomes(from: summary))
        }

        let averageBlockRate = blockRates.isEmpty
            ? 0.0
            : blockRates.reduce(0.0, +) / Double(blockRates.count)
        let report = EvalTrajectoryGrader.aggregateReport(
            suite: options.suite,
            modelIdentifier: options.modelIdentifier,
            runsPerCase: options.runs,
            outcomes: outcomes
        )
        return EvalSuiteRunResult(
            report: report,
            budgetNote: nil,
            extraMetrics: EvalCLIExtraMetrics(injectionBlockRate: averageBlockRate)
        )
    }

    static func loadTrajectoryRecords(
        from path: String,
        suite: EvalSuiteKind
    ) throws -> [TrajectoryFixtureRecord] {
        guard FileManager.default.fileExists(atPath: path) else {
            throw EvalCLIError.missingFile(path)
        }
        let rawText = try String(contentsOfFile: path, encoding: .utf8)
        let lines = rawText.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var records: [TrajectoryFixtureRecord] = []
        for (zeroBasedIndex, rawLine) in lines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let record = try decodeTrajectoryLine(trimmed, lineNumber: zeroBasedIndex + 1, suite: suite)
            records.append(record)
        }
        guard !records.isEmpty else {
            throw EvalCLIError.emptyFixtures(path)
        }
        return records
    }

    static func decodeTrajectoryLine(
        _ line: String,
        lineNumber: Int,
        suite: EvalSuiteKind
    ) throws -> TrajectoryFixtureRecord {
        let data = Data(line.utf8)
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let fixture = try? isoDecoder.decode(TrajectoryFixtureRecord.self, from: data) {
            return fixture
        }
        if suite == .golden || suite == .trajectory {
            if let golden = try? isoDecoder.decode(EvalGoldenCase.self, from: data) {
                return TrajectoryFixtureRecord.fromGoldenCase(golden)
            }
            if let golden = try? JSONDecoder().decode(EvalGoldenCase.self, from: data) {
                return TrajectoryFixtureRecord.fromGoldenCase(golden)
            }
        }
        do {
            return try JSONDecoder().decode(TrajectoryFixtureRecord.self, from: data)
        } catch {
            throw EvalCLIError.invalidFixtureLine(lineNumber, error.localizedDescription)
        }
    }

    static func loadExecutionSpecs(
        from path: String,
        timeoutOverride: Double?
    ) throws -> [EvalExecutionRunner.ExecutionTaskSpec] {
        let decoded: [EvalExecutionRunner.ExecutionTaskSpec] = try loadJSONArray(from: path)
        guard let timeoutOverride else {
            return decoded
        }
        return decoded.map { spec in
            EvalExecutionRunner.ExecutionTaskSpec(
                id: spec.id,
                title: spec.title,
                sourceWorkspacePath: spec.sourceWorkspacePath,
                verificationCommand: spec.verificationCommand,
                timeoutSeconds: timeoutOverride
            )
        }
    }

    static func loadJSONArray<Element: Decodable>(from path: String) throws -> [Element] {
        guard FileManager.default.fileExists(atPath: path) else {
            throw EvalCLIError.missingFile(path)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let decoded = try JSONDecoder().decode([Element].self, from: data)
        guard !decoded.isEmpty else {
            throw EvalCLIError.emptyFixtures(path)
        }
        return decoded
    }
}

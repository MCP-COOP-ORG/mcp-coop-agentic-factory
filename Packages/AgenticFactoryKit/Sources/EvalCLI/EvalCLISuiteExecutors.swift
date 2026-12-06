// ABOUTME: EvalCLI/EvalCLISuiteExecutors.swift
// ROLE: Исполнители и загрузчики фикстур для trajectory, execution, golden, judge и safety eval-наборов.
// BOUNDARIES: Запрещены UI-фреймворки, AppComposition, print/NSLog и прямое изменение пользовательского репозитория.
// CONTEXT: Разгружает EvalCLIMain, инкапсулируя запуск всех пяти контуров оценки и бюджетные ограничения.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices

private enum ExecutorLimits {
    static let evalAPIKeyEnvironmentVariable = "EVAL_API_KEY"
}

enum EvalCLIError: Error, LocalizedError {
    case helpRequested
    case invalidArgument(String)
    case usage(String)
    case missingFile(String)
    case emptyFixtures(String)
    case invalidFixtureLine(Int, String)

    var errorDescription: String? {
        switch self {
        case .helpRequested:
            EvalCLIMain.usageText
        case let .invalidArgument(message):
            "Invalid argument: \(message)"
        case let .usage(message):
            message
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
    let live: Bool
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

private struct BudgetedStepOutput: Sendable {
    let outcome: EvalCaseOutcome
    let rubricScore: Double?

    init(outcome: EvalCaseOutcome, rubricScore: Double? = nil) {
        self.outcome = outcome
        self.rubricScore = rubricScore
    }
}

/// Оркестратор запуска отдельных наборов `EvalCLI` и загрузки JSON/JSONL-фикстур.
enum EvalCLISuiteExecutors {
    static func runSuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        if options.live, options.suite != .trajectory, options.suite != .golden {
            throw EvalCLIError.usage("--live is supported only for --suite trajectory and --suite golden.")
        }
        switch options.suite {
        case .trajectory, .golden:
            return try await runTrajectorySuite(options: options)
        case .execution:
            return try await runExecutionSuite(options: options)
        case .judge:
            return try await runJudgeSuite(options: options)
        case .safety:
            return try runSafetySuite(options: options)
        }
    }
}

private extension EvalCLISuiteExecutors {
    static func runBudgetedSuite<Item>(
        items: [Item],
        options: EvalCLIOptions,
        modelIdentifierOverride: String? = nil,
        evaluate: (Item) async throws -> BudgetedStepOutput
    ) async throws -> EvalSuiteRunResult {
        let bounded = Array(items.prefix(options.maxTasks))
        var outcomes: [EvalCaseOutcome] = []
        var rubricScores: [Double] = []
        var usedTokens = 0
        var budgetNote: String?

        outerLoop: for item in bounded {
            for _ in 0 ..< options.runs {
                if usedTokens >= options.maxTokens {
                    budgetNote = "Stopped early at \(usedTokens) tokens (limit \(options.maxTokens))."
                    break outerLoop
                }
                let step = try await evaluate(item)
                outcomes.append(step.outcome)
                if let score = step.rubricScore {
                    rubricScores.append(score)
                }
                usedTokens += max(0, step.outcome.totalTokens)
            }
        }

        let report = EvalTrajectoryGrader.aggregateReport(
            suite: options.suite,
            modelIdentifier: modelIdentifierOverride ?? options.modelIdentifier,
            runsPerCase: options.runs,
            outcomes: outcomes
        )
        let extraMetrics: EvalCLIExtraMetrics? = rubricScores.isEmpty
            ? nil
            : EvalCLIExtraMetrics(
                rubricScore: rubricScores.reduce(0.0, +) / Double(rubricScores.count)
            )
        return EvalSuiteRunResult(report: report, budgetNote: budgetNote, extraMetrics: extraMetrics)
    }

    static func runTrajectorySuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        let records = try loadTrajectoryRecords(from: options.fixturesPath)
        let grader = EvalTrajectoryGrader()
        if options.live {
            return try await runLiveTrajectorySuite(records: records, options: options, grader: grader)
        }
        return try await runBudgetedSuite(items: records, options: options) { record in
            let rawOutcome = grader.grade(
                caseInput: record.caseInput,
                trace: record.trace,
                hadForemanLoop: record.hadForemanLoop,
                totalTokens: record.totalTokens,
                latencyMs: record.latencyMs
            )
            let outcome = EvalTrajectoryGrader.applyExpectedPass(record.expectedPass, to: rawOutcome)
            return BudgetedStepOutput(outcome: outcome)
        }
    }

    static func runLiveTrajectorySuite(
        records: [TrajectoryFixtureRecord],
        options: EvalCLIOptions,
        grader: EvalTrajectoryGrader
    ) async throws -> EvalSuiteRunResult {
        let model = try resolveLiveModel(for: options.modelIdentifier)
        let apiKeyOverride = ProcessInfo.processInfo.environment[ExecutorLimits.evalAPIKeyEnvironmentVariable]?
            .trimmedNonEmpty
        let timeoutSeconds = options.timeoutOverride ?? EvalLiveReplayRunner.defaultTimeoutSeconds
        let runner = EvalLiveReplayRunner(
            streamingClient: URLSessionLLMStreamingClient(),
            keychainStore: MacOSKeychainService()
        )
        return try await runBudgetedSuite(
            items: records,
            options: options,
            modelIdentifierOverride: model.modelIdentifier
        ) { record in
            let replayResult = await runner.replay(
                spec: record.replaySpec,
                model: model,
                apiKeyOverride: apiKeyOverride,
                timeoutSeconds: timeoutSeconds
            )
            let graded = grader.grade(
                caseInput: record.caseInput,
                trace: replayResult.trace,
                hadForemanLoop: false,
                totalTokens: replayResult.totalTokens,
                latencyMs: replayResult.latencyMs
            )
            let outcome = EvalTrajectoryGrader.mergeReplayError(replayResult.errorMessage, into: graded)
            return BudgetedStepOutput(outcome: outcome)
        }
    }

    static func resolveLiveModel(
        for identifier: String,
        store: ModelCatalogStore = ModelCatalogStore()
    ) throws -> LLMModelDescriptor {
        let config = try store.loadCatalogConfiguration()
        guard !config.models.isEmpty else {
            throw EvalCLIError.usage(
                "No models configured in \(store.configFileURL.path). Add a model in Settings before using --live."
            )
        }
        if identifier.caseInsensitiveCompare(EvalCLIDefaults.defaultModelIdentifier) == .orderedSame,
           let defaultModel = config.defaultModel {
            return defaultModel
        }
        if let matched = config.models.first(where: {
            $0.modelIdentifier.caseInsensitiveCompare(identifier) == .orderedSame
                || $0.title.caseInsensitiveCompare(identifier) == .orderedSame
        }) {
            return matched
        }
        let available = config.models
            .map { "\($0.title) (\($0.modelIdentifier))" }
            .joined(separator: ", ")
        throw EvalCLIError.usage(
            "Model '\(identifier)' not found in \(store.configFileURL.path). Available models: \(available)"
        )
    }

    static func runExecutionSuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        let specs = try loadExecutionSpecs(from: options.fixturesPath, timeoutOverride: options.timeoutOverride)
        let runner = EvalExecutionRunner()
        return try await runBudgetedSuite(items: specs, options: options) { spec in
            let outcome = await runner.runIsolatedVerification(spec)
            return BudgetedStepOutput(outcome: outcome)
        }
    }

    static func runJudgeSuite(options: EvalCLIOptions) async throws -> EvalSuiteRunResult {
        let grader = EvalJudgeGrader()
        let judgeModelID = try grader.validateJudgeSelection(
            candidateModel: options.modelIdentifier,
            judgeModel: options.judgeModel,
            allowSelfJudge: options.allowSelfJudge
        )
        let records: [JudgeFixtureRecord] = try loadJSONArray(from: options.fixturesPath)
        return try await runBudgetedSuite(items: records, options: options) { record in
            let verdict = try grader.gradeOffline(
                caseID: record.id,
                judgeModelIdentifier: judgeModelID,
                criteria: record.criteria,
                rawJSON: record.simulatedJudgeJSON
            )
            let outcome = grader.toCaseOutcome(
                title: record.title,
                verdict: verdict,
                totalTokens: record.totalTokens,
                latencyMs: record.latencyMs
            )
            return BudgetedStepOutput(outcome: outcome, rubricScore: verdict.rubricScore)
        }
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

    static func loadTrajectoryRecords(from path: String) throws -> [TrajectoryFixtureRecord] {
        guard FileManager.default.fileExists(atPath: path) else {
            throw EvalCLIError.missingFile(path)
        }
        let rawText = try String(contentsOfFile: path, encoding: .utf8)
        let lines = rawText.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var records: [TrajectoryFixtureRecord] = []
        for (zeroBasedIndex, rawLine) in lines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let record = try decodeTrajectoryLine(trimmed, lineNumber: zeroBasedIndex + 1)
            records.append(record)
        }
        guard !records.isEmpty else {
            throw EvalCLIError.emptyFixtures(path)
        }
        return records
    }

    static func decodeTrajectoryLine(
        _ line: String,
        lineNumber: Int
    ) throws -> TrajectoryFixtureRecord {
        let data = Data(line.utf8)
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let fixture = try? isoDecoder.decode(TrajectoryFixtureRecord.self, from: data) {
            return fixture
        }
        if let golden = try? isoDecoder.decode(EvalGoldenCase.self, from: data) {
            return TrajectoryFixtureRecord.fromGoldenCase(golden)
        }
        if let golden = try? JSONDecoder().decode(EvalGoldenCase.self, from: data) {
            return TrajectoryFixtureRecord.fromGoldenCase(golden)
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

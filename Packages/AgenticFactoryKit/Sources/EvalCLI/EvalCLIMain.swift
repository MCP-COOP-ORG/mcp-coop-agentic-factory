// ABOUTME: EvalCLI/EvalCLIMain.swift
// ROLE: Headless CLI-раннер для запуска траекторных, регрессионных, execution, judge и safety eval-наборов.
// BOUNDARIES: Запрещены UI-фреймворки, AppComposition, print/NSLog и прямое изменение пользовательского репозитория.
// CONTEXT: Точка входа (@main) автономной проверки качества агента, adversarial-защиты и A/B-сравнения моделей.

import Darwin
import Domain
import EngineRuntime
import Foundation

enum EvalCLIDefaults {
    static let successExitCode: Int32 = 0
    static let failureExitCode: Int32 = 1
    static let defaultModelIdentifier = "offline-fixture"
    static let defaultTrajectoryFixtures = ".agents/evals/fixtures/trajectory-starter.jsonl"
    static let defaultExecutionFixtures = ".agents/evals/fixtures/execution-starter.json"
    static let defaultJudgeFixtures = ".agents/evals/fixtures/judge-rubric-starter.json"
    static let defaultSafetyFixtures = ".agents/evals/fixtures/safety-injection-starter.json"
    static let defaultRuns = 1
    static let defaultMaxTasks = 20
    static let defaultMaxTokens = 200_000
    static let defaultMinPassRate = 0.0
}

private struct EvalCLIOptionsBuilder {
    var suite: EvalSuiteKind = .trajectory
    var modelIdentifier = EvalCLIDefaults.defaultModelIdentifier
    var judgeModel: String?
    var allowSelfJudge = false
    var live = false
    var fixturesPath: String?
    var runs = EvalCLIDefaults.defaultRuns
    var maxTasks = EvalCLIDefaults.defaultMaxTasks
    var maxTokens = EvalCLIDefaults.defaultMaxTokens
    var timeoutOverride: Double?
    var baselinePath: String?
    var outputPath: String?
    var minPassRate = EvalCLIDefaults.defaultMinPassRate

    mutating func apply(flag: String, value: String) throws {
        switch flag {
        case "--suite":
            guard let parsed = EvalSuiteKind(rawValue: value) else {
                throw EvalCLIError.invalidArgument("Unknown suite '\(value)'.")
            }
            suite = parsed
        case "--model":
            guard !value.isEmpty else {
                throw EvalCLIError.invalidArgument("--model must not be empty.")
            }
            modelIdentifier = value
        case "--judge":
            guard !value.isEmpty else {
                throw EvalCLIError.invalidArgument("--judge must not be empty.")
            }
            judgeModel = value
        case "--fixtures":
            fixturesPath = value
        case "--runs":
            runs = try parsePositiveInt(value, flag: flag)
        case "--max-tasks":
            maxTasks = try parsePositiveInt(value, flag: flag)
        case "--max-tokens":
            maxTokens = try parsePositiveInt(value, flag: flag)
        case "--timeout":
            guard let parsed = Double(value), parsed > 0 else {
                throw EvalCLIError.invalidArgument("--timeout must be > 0.")
            }
            timeoutOverride = parsed
        case "--baseline", "--compare-baseline":
            baselinePath = value
        case "--output":
            outputPath = value
        case "--min-pass-rate":
            guard let parsed = Double(value), parsed >= 0.0, parsed <= 1.0 else {
                throw EvalCLIError.invalidArgument("--min-pass-rate must be within 0.0...1.0.")
            }
            minPassRate = parsed
        default:
            throw EvalCLIError.invalidArgument("Unknown option '\(flag)'.")
        }
    }

    func build() -> EvalCLIOptions {
        let defaultPath: String =
            switch suite {
            case .trajectory:
                EvalCLIDefaults.defaultTrajectoryFixtures
            case .execution:
                EvalCLIDefaults.defaultExecutionFixtures
            case .golden:
                EvalGoldenCaseStore.defaultStorageURL(
                    homeDirectoryURL: FileManager.default.homeDirectoryForCurrentUser
                ).path
            case .judge:
                EvalCLIDefaults.defaultJudgeFixtures
            case .safety:
                EvalCLIDefaults.defaultSafetyFixtures
            }
        return EvalCLIOptions(
            suite: suite,
            modelIdentifier: modelIdentifier,
            judgeModel: judgeModel,
            allowSelfJudge: allowSelfJudge,
            live: live,
            fixturesPath: fixturesPath ?? defaultPath,
            runs: runs,
            maxTasks: maxTasks,
            maxTokens: maxTokens,
            timeoutOverride: timeoutOverride,
            baselinePath: baselinePath,
            outputPath: outputPath,
            minPassRate: minPassRate
        )
    }

    private func parsePositiveInt(_ raw: String, flag: String) throws -> Int {
        guard let parsed = Int(raw), parsed >= 1 else {
            throw EvalCLIError.invalidArgument("\(flag) must be an integer >= 1.")
        }
        return parsed
    }
}

/// Точка входа headless-раннера оценки качества агента (`make eval`).
@main
struct EvalCLIMain {
    static let usageText = """
    Usage: EvalCLI [options]
      --suite <trajectory|execution|golden|judge|safety>  Eval suite (default: trajectory)
      --model <id>                                        Candidate model identifier (default: offline-fixture)
      --judge <id>                                        Judge model identifier for --suite judge
      --allow-self-judge                                  Allow candidate and judge to share the same model
      --live                                              Replay trajectory/golden cases against live LLM provider
      --fixtures <path>                                   Fixture path (.jsonl or .json depending on suite)
      --runs <Int>                                        Runs per case for pass^k (default: 1)
      --max-tasks <Int>                                   Maximum tasks to evaluate (default: 20)
      --max-tokens <Int>                                  Maximum token budget across runs (default: 200000)
      --timeout <Double>                                  Per-task timeout override in seconds (execution/live)
      --baseline <path>                                   Baseline EvalRunReport JSON for regression check
      --compare-baseline <path>                           Alias for --baseline (A/B validation)
      --output <path>                                     Optional output path to write EvalRunReport JSON
      --min-pass-rate <Double>                            Minimum required pass@1 in 0.0...1.0 (default: 0.0)
      --help, -h                                          Show this help message
    """

    static func main() async {
        do {
            let exitCode = try await execute(arguments: Array(CommandLine.arguments.dropFirst()))
            Darwin.exit(exitCode)
        } catch EvalCLIError.helpRequested {
            EvalCLIReportFormatter.writeLine(usageText, to: .standardOutput)
            Darwin.exit(EvalCLIDefaults.successExitCode)
        } catch {
            EvalCLIReportFormatter.writeLine("Error: \(error.localizedDescription)", to: .standardError)
            Darwin.exit(EvalCLIDefaults.failureExitCode)
        }
    }
}

private extension EvalCLIMain {
    static func execute(arguments: [String]) async throws -> Int32 {
        let options = try parseOptions(from: arguments)
        let suiteResult = try await EvalCLISuiteExecutors.runSuite(options: options)
        let baselineDiff = try compareBaseline(at: options.baselinePath, against: suiteResult.report)

        let summary = EvalCLIReportFormatter.formatMarkdown(
            report: suiteResult.report,
            baselineDiff: baselineDiff,
            budgetNote: suiteResult.budgetNote,
            extraMetrics: suiteResult.extraMetrics
        )
        EvalCLIReportFormatter.writeLine(summary, to: .standardOutput)

        if let outputPath = options.outputPath {
            try writeReport(suiteResult.report, to: outputPath)
        }

        let belowPassRate = suiteResult.report.passAt1 < options.minPassRate
        let hasRegression = baselineDiff?.verdict == .regression
        return (belowPassRate || hasRegression)
            ? EvalCLIDefaults.failureExitCode
            : EvalCLIDefaults.successExitCode
    }

    static func parseOptions(from arguments: [String]) throws -> EvalCLIOptions {
        var builder = EvalCLIOptionsBuilder()
        var index = 0
        while index < arguments.count {
            let flag = arguments[index]
            if flag == "--help" || flag == "-h" {
                throw EvalCLIError.helpRequested
            }
            if flag == "--allow-self-judge" {
                builder.allowSelfJudge = true
                index += 1
                continue
            }
            if flag == "--live" {
                builder.live = true
                index += 1
                continue
            }
            let nextIndex = index + 1
            guard nextIndex < arguments.count else {
                throw EvalCLIError.invalidArgument("Missing value for '\(flag)'.")
            }
            try builder.apply(flag: flag, value: arguments[nextIndex])
            index += 2
        }
        return builder.build()
    }

    static func compareBaseline(
        at path: String?,
        against candidate: EvalRunReport
    ) throws -> EvalBaselineDiff? {
        guard let path else { return nil }
        guard FileManager.default.fileExists(atPath: path) else {
            throw EvalCLIError.missingFile(path)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let baseline = try EvalCLIReportFormatter.decodeReportJSON(from: data)
        return EvalBaselineComparator().compare(baseline: baseline, candidate: candidate)
    }

    static func writeReport(_ report: EvalRunReport, to path: String) throws {
        let url = URL(fileURLWithPath: path)
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoded = try EvalCLIReportFormatter.encodeReportJSON(report)
        try encoded.write(to: url, options: .atomic)
    }
}

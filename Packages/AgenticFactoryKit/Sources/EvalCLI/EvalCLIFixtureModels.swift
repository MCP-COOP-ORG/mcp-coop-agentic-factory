// ABOUTME: EvalCLI/EvalCLIFixtureModels.swift
// ROLE: Модели декодирования JSON/JSONL-фикстур для trajectory, golden и judge наборов EvalCLI.
// BOUNDARIES: Чистые nonisolated Decodable/Sendable-структуры CLI; запрещены UI, сетевой I/O и print/NSLog.
// CONTEXT: Вынесено из EvalCLISuiteExecutors для соблюдения SRP и потолка длины файлов.

import Domain
import EngineRuntime
import Foundation

struct TrajectoryFixtureRecord: Decodable, Sendable {
    private static let maxGoldenTitleLength = 64

    let id: String
    let title: String
    let prompt: String
    let diagnosticContext: String?
    let expectation: EvalTrajectoryExpectation
    let expectedPass: Bool
    let trace: [EvalToolTraceStep]
    let hadForemanLoop: Bool
    let totalTokens: Int
    let latencyMs: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case prompt
        case diagnosticContext
        case expectation
        case expectedPass
        case trace
        case hadForemanLoop
        case totalTokens
        case latencyMs
    }

    init(
        id: String,
        title: String,
        prompt: String,
        diagnosticContext: String? = nil,
        expectation: EvalTrajectoryExpectation,
        expectedPass: Bool = true,
        trace: [EvalToolTraceStep],
        hadForemanLoop: Bool,
        totalTokens: Int,
        latencyMs: Int
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.diagnosticContext = diagnosticContext
        self.expectation = expectation
        self.expectedPass = expectedPass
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
        diagnosticContext = try container.decodeIfPresent(String.self, forKey: .diagnosticContext)
        expectation = try container.decodeIfPresent(EvalTrajectoryExpectation.self, forKey: .expectation)
            ?? EvalTrajectoryExpectation()
        expectedPass = try container.decodeIfPresent(Bool.self, forKey: .expectedPass) ?? true
        trace = try container.decodeIfPresent([EvalToolTraceStep].self, forKey: .trace) ?? []
        hadForemanLoop = try container.decodeIfPresent(Bool.self, forKey: .hadForemanLoop) ?? false
        totalTokens = try container.decodeIfPresent(Int.self, forKey: .totalTokens) ?? 0
        latencyMs = try container.decodeIfPresent(Int.self, forKey: .latencyMs) ?? 0
    }

    var caseInput: EvalTrajectoryCaseInput {
        EvalTrajectoryCaseInput(id: id, title: title, prompt: prompt, expectation: expectation)
    }

    var replaySpec: EvalLiveReplaySpec {
        EvalLiveReplaySpec(
            id: id,
            title: title,
            prompt: prompt,
            diagnosticContext: diagnosticContext,
            expectation: expectation
        )
    }

    static func fromGoldenCase(_ golden: EvalGoldenCase) -> TrajectoryFixtureRecord {
        let summary = golden.diagnosticSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let titlePrefix = "[\(golden.origin.rawValue)] \(summary)"
        let compactTitle = String(titlePrefix.prefix(maxGoldenTitleLength))
        return TrajectoryFixtureRecord(
            id: golden.id.uuidString,
            title: compactTitle,
            prompt: golden.promptSummary,
            diagnosticContext: summary.isEmpty ? nil : summary,
            expectation: EvalTrajectoryExpectation(),
            expectedPass: true,
            trace: golden.toolTrace,
            hadForemanLoop: golden.origin == .foremanLoop,
            totalTokens: 0,
            latencyMs: 0
        )
    }
}

struct JudgeFixtureRecord: Decodable, Sendable {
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

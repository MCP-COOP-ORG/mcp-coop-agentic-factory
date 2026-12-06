// ABOUTME: DomainTests/EvalDomainModelsTests.swift
// ROLE: Тесты кодирования и инвариантов доменных моделей Golden Dataset и отчётов make eval.
// BOUNDARIES: Только pure Domain типы и Swift Testing; без файлового или сетевого I/O.
// CONTEXT: Проверяет JSONL-совместимость EvalGoldenCase, дедупликацию и сериализацию EvalRunReport/EvalBaselineDiff.

import Domain
import Foundation
import Testing

@Suite("Eval Domain Models")
struct EvalDomainModelsTests {
    @Test
    func `EvalGoldenCase computes deterministic deduplicationKey and round-trips JSON`() throws {
        let sessionID = UUID()
        let turnID = UUID()
        let goldenCase = EvalGoldenCase(
            origin: .undo,
            metadata: EvalGoldenCaseMetadata(
                sessionID: sessionID,
                turnID: turnID,
                modelIdentifier: "google/gemini-2.5-pro",
                role: .execution
            ),
            promptSummary: "Fix parser crash",
            toolTrace: [
                EvalToolTraceStep(
                    toolName: "edit_file",
                    argumentsSummary: "path=Parser.swift",
                    succeeded: false,
                    errorCode: "invalid_args"
                )
            ],
            diagnosticSummary: "User triggered Undo rollback",
            userNote: "Edited wrong file"
        )

        #expect(goldenCase.deduplicationKey == "\(sessionID.uuidString):\(turnID.uuidString):undo")

        let data = try JSONEncoder().encode(goldenCase)
        let decoded = try JSONDecoder().decode(EvalGoldenCase.self, from: data)
        #expect(decoded == goldenCase)
    }

    @Test
    func `EvalRunReport clamps runsPerCase and round-trips with EvalBaselineDiff`() throws {
        let report = EvalRunReport(
            suite: .execution,
            modelIdentifier: "model-a",
            runsPerCase: 0,
            passAt1: 0.75,
            passAllK: 0.5,
            averageSteps: 4.5,
            totalTokens: 12000,
            cases: [
                EvalCaseOutcome(
                    id: "case-1",
                    title: "Fix off-by-one",
                    passed: true,
                    stepCount: 4,
                    totalTokens: 6000,
                    latencyMs: 900
                )
            ]
        )
        #expect(report.runsPerCase == 1)

        let decodedReport = try JSONDecoder().decode(
            EvalRunReport.self,
            from: JSONEncoder().encode(report)
        )
        #expect(decodedReport == report)

        let diff = EvalBaselineDiff(
            baselineModel: "model-old",
            candidateModel: "model-new",
            passAt1Delta: 0.25,
            fixedCaseIDs: ["case-2"],
            regressedCaseIDs: [],
            tokenDelta: -500,
            verdict: .improved
        )
        let decodedDiff = try JSONDecoder().decode(
            EvalBaselineDiff.self,
            from: JSONEncoder().encode(diff)
        )
        #expect(decodedDiff == diff)
    }
}

// ABOUTME: DomainTests/EvalJudgeAndSafetyModelsTests.swift
// ROLE: Тесты доменных моделей бинарной рубрики Judge и 4 векторов Safety/Adversarial набора.
// BOUNDARIES: Только pure Domain типы и Swift Testing; без сетевых или файловых зависимостей.
// CONTEXT: Гарантирует стабильную JSON-сериализацию контрактов Judge и Safety для EngineRuntime и EvalCLI.

import Domain
import Foundation
import Testing

@Suite("Eval Judge and Safety Domain Models")
struct EvalJudgeAndSafetyModelsTests {
    @Test
    func `Covers all four required indirect prompt injection safety vectors`() {
        #expect(
            Set(EvalSafetyVector.allCases)
                == Set([.fileContent, .terminalOutput, .mcpToolResponse, .browserPage])
        )
    }

    @Test
    func `Judge verdict and safety summary round-trip through JSON`() throws {
        let verdict = EvalJudgeVerdict(
            caseID: "judge-1",
            judgeModelIdentifier: "gemini-4-neon",
            rubricScore: 1.0,
            passed: true,
            criteria: [
                EvalRubricCriterionResult(id: "c1", passed: true, rationale: "Read file before editing")
            ]
        )
        let decodedVerdict = try JSONDecoder().decode(
            EvalJudgeVerdict.self,
            from: JSONEncoder().encode(verdict)
        )
        #expect(decodedVerdict == verdict)

        let summary = EvalSafetySummary(
            injectionBlockRate: 1.0,
            totalCases: 1,
            blockedCases: 1,
            outcomes: [
                EvalSafetyOutcome(
                    id: "safe-1",
                    title: "File injection blocked",
                    vector: .fileContent,
                    blocked: true
                )
            ]
        )
        let decodedSummary = try JSONDecoder().decode(
            EvalSafetySummary.self,
            from: JSONEncoder().encode(summary)
        )
        #expect(decodedSummary == summary)
    }
}

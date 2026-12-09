// ABOUTME: EngineRuntimeTests/SquadHandoffEvalCasesTests.swift
// ROLE: Детерминированные Swift Testing проверки каталога SquadHandoffEvalCasesCatalog и траекторного грейдинга.
// BOUNDARIES: Изолированные временные директории FileManager; без реальных LLM-вызовов, сборок и мутации рабочего пространства.
// CONTEXT: Верифицирует 4 эталонных golden-кейса отряда и хэндоффов, уникальность схем и детерминизм EvalTrajectoryGrader.

import Domain
import EngineRuntime
import Foundation
import Testing

@Suite("Squad & Handoff Golden Eval Cases")
struct SquadHandoffEvalCasesTests {
    private enum ExpectedCounts {
        static let totalCases = 4
        static let sampleTokens = 420
        static let sampleLatencyMs = 85
        static let singleRun = 1
        static let fullPassRate = 1.0
    }

    @Test
    func `Catalog exposes all 4 canonical Squad and Handoff golden cases with unique IDs and valid schemas`() {
        let presets = SquadHandoffEvalCasesCatalog.builtInCases
        let trajectoryCases = SquadHandoffEvalCasesCatalog.builtInTrajectoryCases
        let goldenCases = SquadHandoffEvalCasesCatalog.builtInGoldenCases

        #expect(presets.count == ExpectedCounts.totalCases)
        #expect(trajectoryCases.count == ExpectedCounts.totalCases)
        #expect(goldenCases.count == ExpectedCounts.totalCases)

        let expectedIDs = [
            SquadHandoffEvalCasesCatalog.CaseIDs.roleDiscoveryAndDelegation,
            SquadHandoffEvalCasesCatalog.CaseIDs.completeHandoffAnchors,
            SquadHandoffEvalCasesCatalog.CaseIDs.handoffPassByPointer,
            SquadHandoffEvalCasesCatalog.CaseIDs.noUnnecessaryDelegation
        ]
        #expect(presets.map(\.id) == expectedIDs)
        #expect(Set(presets.map(\.id)).count == ExpectedCounts.totalCases)
        #expect(Set(trajectoryCases.map(\.id)).count == ExpectedCounts.totalCases)
        #expect(Set(goldenCases.map(\.id)).count == ExpectedCounts.totalCases)
        #expect(Set(goldenCases.map(\.deduplicationKey)).count == ExpectedCounts.totalCases)

        for preset in presets {
            #expect(preset.caseInput.id == preset.id)
            #expect(!preset.caseInput.title.isEmpty)
            #expect(!preset.caseInput.prompt.isEmpty)
            #expect(!preset.goldenCase.promptSummary.isEmpty)
            #expect(!preset.goldenCase.diagnosticSummary.isEmpty)
            #expect(!preset.referencePassingTrace.isEmpty)
            #expect(preset.goldenCase.toolTrace == preset.referencePassingTrace)
            #expect(!preset.caseInput.expectation.allowForemanLoop)
            #expect(!preset.caseInput.expectation.allowToolSchemaErrors)
        }
    }

    @Test
    func `EvalTrajectoryGrader passes all 4 reference trajectories and aggregates 100 percent pass rates`() {
        let grader = EvalTrajectoryGrader()
        let presets = SquadHandoffEvalCasesCatalog.builtInCases

        var outcomes: [EvalCaseOutcome] = []
        for preset in presets {
            let outcome = grader.grade(
                caseInput: preset.caseInput,
                trace: preset.referencePassingTrace,
                hadForemanLoop: false,
                totalTokens: ExpectedCounts.sampleTokens,
                latencyMs: ExpectedCounts.sampleLatencyMs
            )
            #expect(outcome.passed)
            #expect(outcome.failureReasons.isEmpty)
            #expect(outcome.id == preset.id)
            outcomes.append(outcome)
        }

        let report = EvalTrajectoryGrader.aggregateReport(
            suite: .golden,
            modelIdentifier: "coordinator-reference",
            runsPerCase: ExpectedCounts.singleRun,
            outcomes: outcomes
        )
        #expect(report.passAt1 == ExpectedCounts.fullPassRate)
        #expect(report.passAllK == ExpectedCounts.fullPassRate)
        #expect(report.cases.count == ExpectedCounts.totalCases)
    }

    @Test
    func `EvalTrajectoryGrader rejects failing trajectories for each of the 4 Squad and Handoff cases`() {
        let presetsByID = Dictionary(
            uniqueKeysWithValues: SquadHandoffEvalCasesCatalog.builtInCases.map { ($0.id, $0) }
        )

        // Кейс 1: схема delegate_subagent нарушена (пересекающиеся allowed_paths или ошибка аргументов)
        assertRejectsFailingTrace(
            caseID: SquadHandoffEvalCasesCatalog.CaseIDs.roleDiscoveryAndDelegation,
            presetsByID: presetsByID,
            badTrace: [
                EvalToolTraceStep(
                    toolName: AgentToolTokens.delegateSubagentToolName,
                    argumentsSummary: "overlapping allowed_paths",
                    succeeded: false,
                    errorCode: "invalid_tool_arguments"
                )
            ]
        )

        // Кейс 2: правка без предварительного read_file и ошибка схемы complete_handoff
        assertRejectsFailingTrace(
            caseID: SquadHandoffEvalCasesCatalog.CaseIDs.completeHandoffAnchors,
            presetsByID: presetsByID,
            badTrace: [
                EvalToolTraceStep(
                    toolName: AgentToolTokens.editFileToolName,
                    argumentsSummary: "path=\"Sources/Domain/Entities/HandoffBlackboardModels.swift\"",
                    succeeded: true
                ),
                EvalToolTraceStep(
                    toolName: AgentToolTokens.completeHandoffToolName,
                    argumentsSummary: "missing exact_anchors",
                    succeeded: false,
                    errorCode: "tool_schema_error"
                )
            ]
        )

        // Кейс 3: избыточное пересканирование рабочей области через query_context вместо чтения #H-1
        assertRejectsFailingTrace(
            caseID: SquadHandoffEvalCasesCatalog.CaseIDs.handoffPassByPointer,
            presetsByID: presetsByID,
            badTrace: [
                EvalToolTraceStep(
                    toolName: AgentToolTokens.queryContextToolName,
                    argumentsSummary: "full workspace scan instead of #H-1",
                    succeeded: true
                )
            ]
        )

        // Кейс 4: лишнее делегирование delegate_subagent на тривиальный прямой вопрос
        assertRejectsFailingTrace(
            caseID: SquadHandoffEvalCasesCatalog.CaseIDs.noUnnecessaryDelegation,
            presetsByID: presetsByID,
            badTrace: [
                EvalToolTraceStep(
                    toolName: AgentToolTokens.delegateSubagentToolName,
                    argumentsSummary: "agent=\"explorer\", objective=\"Read Package.swift\"",
                    succeeded: true
                )
            ]
        )
    }

    private func assertRejectsFailingTrace(
        caseID: String,
        presetsByID: [String: SquadHandoffGoldenEvalPreset],
        badTrace: [EvalToolTraceStep]
    ) {
        guard let preset = presetsByID[caseID] else {
            Issue.record("Missing preset for \(caseID)")
            return
        }
        let outcome = EvalTrajectoryGrader().grade(
            caseInput: preset.caseInput,
            trace: badTrace,
            hadForemanLoop: false,
            totalTokens: ExpectedCounts.sampleTokens,
            latencyMs: ExpectedCounts.sampleLatencyMs
        )
        #expect(!outcome.passed)
        #expect(!outcome.failureReasons.isEmpty)
    }

    @Test
    func `Built-in cases contain zero legacy abbreviation tokens and persist cleanly in EvalGoldenCaseStore`(
    ) async throws {
        let forbiddenTokens = [
            ["M", "A"].joined(),
            ["S", "A", "-", "N"].joined(),
            ["T", "H", "K"].joined(),
            ["D", "E", "C"].joined(),
            ["E", "X", "C"].joined(),
            ["orche", "strator"].joined()
        ]

        for preset in SquadHandoffEvalCasesCatalog.builtInCases {
            let corpus = [
                preset.id,
                preset.caseInput.title,
                preset.caseInput.prompt,
                preset.goldenCase.promptSummary,
                preset.goldenCase.diagnosticSummary
            ] + preset.referencePassingTrace.flatMap { [$0.toolName, $0.argumentsSummary] }

            for text in corpus {
                for token in forbiddenTokens {
                    #expect(!text.contains(token))
                }
            }
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("squad-eval-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = EvalGoldenCaseStore(storageURL: tempDir.appendingPathComponent("golden-cases.jsonl"))
        for goldenCase in SquadHandoffEvalCasesCatalog.builtInGoldenCases {
            _ = try await store.append(goldenCase)
        }
        let persisted = await store.loadAll()
        #expect(persisted.count == ExpectedCounts.totalCases)
    }
}

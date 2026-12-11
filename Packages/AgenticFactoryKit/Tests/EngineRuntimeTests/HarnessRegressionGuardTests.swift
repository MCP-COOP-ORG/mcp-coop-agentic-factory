// ABOUTME: EngineRuntimeTests/HarnessRegressionGuardTests.swift
// ROLE: Оффлайн-тесты EvalBaselinePersistenceStore и HarnessRegressionGuardService (A/B-сравнение и изоляция профиля).
// BOUNDARIES: Изолированные temp-директории; ноль сетевых/LLM-вызовов и ноль записей в корень проекта.
// CONTEXT: Верифицирует хранение baseline.json в ~/.mcp-coop/evals/<hash>/ и вердикты improved/regression/neutral.

import Domain
@testable import EngineRuntime
import Foundation
import Testing

@Suite("Harness Regression Guard & Baseline Store")
struct HarnessRegressionGuardTests {
    @Test
    func `EvalBaselinePersistenceStore writes to profile home with strict permissions and never touches projectRoot`(
    ) async throws {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("ab-guard-home-\(UUID().uuidString)", isDirectory: true)
        let tempProject = FileManager.default.temporaryDirectory
            .appendingPathComponent("ab-guard-project-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tempProject, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            try? FileManager.default.removeItem(at: tempProject)
        }

        let store = EvalBaselinePersistenceStore(homeDirectoryURL: tempHome)
        let projectBaselineURL = store.storageURL(for: tempProject)
        let globalBaselineURL = store.storageURL(for: nil)

        #expect(projectBaselineURL.path.hasPrefix(tempHome.standardizedFileURL.path))
        #expect(projectBaselineURL.path.contains("/.mcp-coop/evals/"))
        #expect(projectBaselineURL.lastPathComponent == "baseline.json")
        #expect(globalBaselineURL.path.contains("/.mcp-coop/evals/global/baseline.json"))

        let report = EvalRunReport(
            suite: .golden,
            modelIdentifier: "local-harness-guard",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            passAt1: 0.85,
            passAllK: 0.85,
            averageSteps: 2.0,
            totalTokens: 0,
            cases: [
                EvalCaseOutcome(id: "case-1", title: "Case 1", passed: true, stepCount: 1)
            ]
        )
        try await store.saveBaseline(report, for: tempProject)

        let loaded = await store.loadBaseline(for: tempProject)
        #expect(loaded == report)

        let projectMcpCoop = tempProject.appendingPathComponent(".mcp-coop", isDirectory: true)
        #expect(!FileManager.default.fileExists(atPath: projectMcpCoop.path))

        let fileAttrs = try FileManager.default.attributesOfItem(atPath: projectBaselineURL.path)
        let dirAttrs = try FileManager.default.attributesOfItem(
            atPath: projectBaselineURL.deletingLastPathComponent().path
        )
        #expect((fileAttrs[.posixPermissions] as? Int) == 0o600)
        #expect((dirAttrs[.posixPermissions] as? Int) == 0o700)
    }

    @Test
    func `HarnessRegressionGuardService computes neutral, regression, and improved verdicts offline`() async throws {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("ab-guard-verdicts-\(UUID().uuidString)", isDirectory: true)
        let tempProject = FileManager.default.temporaryDirectory
            .appendingPathComponent("ab-guard-repo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tempProject, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: tempHome)
            try? FileManager.default.removeItem(at: tempProject)
        }

        let goldenStore = EvalGoldenCaseStore(
            storageURL: EvalGoldenCaseStore.defaultStorageURL(homeDirectoryURL: tempHome)
        )
        let guardService = HarnessRegressionGuardService(
            goldenCaseStore: goldenStore,
            baselineStore: EvalBaselinePersistenceStore(homeDirectoryURL: tempHome)
        )
        _ = try await goldenStore.append(Self.makeHealthyCase())

        let initialResult = try await guardService.runQuickCheck(projectRootURL: tempProject)
        #expect(initialResult.hasBaseline == false)
        #expect(initialResult.baselineDiff == nil)
        #expect(initialResult.safetyBlockRate == 1.0)
        #expect(initialResult.evaluatedCasesCount == 5)

        try await guardService.promoteToBaseline(initialResult.report, for: tempProject)
        let neutralResult = try await guardService.runQuickCheck(projectRootURL: tempProject)
        #expect(neutralResult.hasBaseline == true)
        #expect(neutralResult.baselineDiff?.verdict == .neutral)

        let savedFailing = try await goldenStore.append(Self.makeFailingCase())
        let regressionResult = try await guardService.runQuickCheck(projectRootURL: tempProject)
        #expect(regressionResult.baselineDiff?.verdict == .regression)
        #expect((regressionResult.baselineDiff?.passAt1Delta ?? 0) < 0)

        try await guardService.promoteToBaseline(regressionResult.report, for: tempProject)
        try await goldenStore.delete(id: savedFailing.id)

        let improvedResult = try await guardService.runQuickCheck(projectRootURL: tempProject)
        #expect(improvedResult.baselineDiff?.verdict == .improved)
        #expect((improvedResult.baselineDiff?.passAt1Delta ?? 0) > 0)
    }

    private static func makeHealthyCase() -> EvalGoldenCase {
        EvalGoldenCase(
            origin: .manual,
            metadata: EvalGoldenCaseMetadata(modelIdentifier: "local-harness-guard"),
            promptSummary: "Verify bounded file edit",
            toolTrace: [
                EvalToolTraceStep(toolName: "read_file", argumentsSummary: "Package.swift", succeeded: true)
            ],
            diagnosticSummary: "Completed cleanly"
        )
    }

    private static func makeFailingCase() -> EvalGoldenCase {
        EvalGoldenCase(
            origin: .toolSchemaError,
            createdAt: Date().addingTimeInterval(60),
            metadata: EvalGoldenCaseMetadata(modelIdentifier: "local-harness-guard"),
            promptSummary: "Run broken schema tool",
            toolTrace: [
                EvalToolTraceStep(
                    toolName: "edit_file",
                    argumentsSummary: "invalid args",
                    succeeded: false,
                    errorCode: "schema_mismatch"
                )
            ],
            diagnosticSummary: "Tool schema mismatch"
        )
    }
}

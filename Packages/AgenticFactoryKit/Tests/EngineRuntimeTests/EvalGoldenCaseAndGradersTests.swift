// ABOUTME: EngineRuntimeTests/EvalGoldenCaseAndGradersTests.swift
// ROLE: Детерминированные юнит-тесты EvalSecretRedactor, EvalGoldenCaseStore, EvalTrajectoryGrader, EvalBaselineComparator и EvalExecutionRunner.
// BOUNDARIES: Изолированные временные каталоги FileManager; без реальных LLM-вызовов и мутации рабочего пространства.
// CONTEXT: Тестовый таргет EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
@testable import EngineRuntime
import Foundation
import Testing

@Suite("Eval Golden Dataset, Graders & Isolated Execution Runner")
struct EvalGoldenCaseAndGradersTests {
    @Test
    func `EvalSecretRedactor strips known secrets, provider keys, Bearer and Google headers`() {
        let raw = """
        Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9
        x-goog-api-key: AIzaSyDummyGoogleKey1234567890
        openai=sk-proj1234567890abcdef anthropic=sk-ant-api03-secretvalue9876
        github=ghp_1234567890abcdef123456 custom=my-private-token
        """
        let redacted = EvalSecretRedactor.redact(raw, knownSecrets: ["my-private-token"])

        #expect(!redacted.contains("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"))
        #expect(!redacted.contains("AIzaSyDummyGoogleKey1234567890"))
        #expect(!redacted.contains("sk-proj1234567890abcdef"))
        #expect(!redacted.contains("sk-ant-api03-secretvalue9876"))
        #expect(!redacted.contains("ghp_1234567890abcdef123456"))
        #expect(!redacted.contains("my-private-token"))
        #expect(redacted.contains("[REDACTED]"))

        let rawCase = EvalGoldenCase(
            origin: .manual,
            metadata: EvalGoldenCaseMetadata(modelIdentifier: "gpt-5"),
            promptSummary: "Use sk-secretkey12345678",
            toolTrace: [
                EvalToolTraceStep(
                    toolName: "run_command",
                    argumentsSummary: "curl -H 'Bearer token_secret_987654321'",
                    succeeded: false,
                    errorCode: "tool_schema_error"
                )
            ],
            diagnosticSummary: "Failed with AIzaSyAbCdEfGhIjKlMnOpQr",
            userNote: "Key ghp_abcdef1234567890 leaked"
        )
        let cleanCase = EvalSecretRedactor.redact(rawCase)
        #expect(!cleanCase.promptSummary.contains("sk-secretkey12345678"))
        #expect(!cleanCase.toolTrace[0].argumentsSummary.contains("token_secret_987654321"))
        #expect(!cleanCase.diagnosticSummary.contains("AIzaSyAbCdEfGhIjKlMnOpQr"))
        #expect(cleanCase.userNote?.contains("ghp_abcdef1234567890") == false)
    }

    @Test
    func `EvalGoldenCaseStore persists, deduplicates, exports JSONL, deletes, and clears cases`() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("eval-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storageURL = tempDir.appendingPathComponent("golden-cases.jsonl")
        let exportURL = tempDir.appendingPathComponent("exports/exported.jsonl")
        let store = EvalGoldenCaseStore(storageURL: storageURL)

        let sessionID = UUID()
        let turnID = UUID()
        let older = EvalGoldenCase(
            origin: .undo,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            metadata: EvalGoldenCaseMetadata(sessionID: sessionID, turnID: turnID, modelIdentifier: "gpt-5"),
            promptSummary: "Fix parser with sk-live1234567890",
            diagnosticSummary: "Reverted file"
        )
        let duplicate = EvalGoldenCase(
            origin: .undo,
            createdAt: Date(timeIntervalSince1970: 1_700_000_050),
            metadata: EvalGoldenCaseMetadata(sessionID: sessionID, turnID: turnID, modelIdentifier: "gpt-5"),
            promptSummary: "Duplicate undo event",
            diagnosticSummary: "Duplicate"
        )
        let newer = EvalGoldenCase(
            origin: .foremanLoop,
            createdAt: Date(timeIntervalSince1970: 1_700_000_100),
            metadata: EvalGoldenCaseMetadata(sessionID: sessionID, turnID: UUID(), modelIdentifier: "claude-4"),
            promptSummary: "Refactor loop",
            diagnosticSummary: "Foreman triggered abort_and_replan"
        )

        let savedOlder = try await store.append(older)
        _ = try await store.append(duplicate)
        let savedNewer = try await store.append(newer)

        #expect(!savedOlder.promptSummary.contains("sk-live1234567890"))
        let loaded = await store.loadAll()
        #expect(loaded.count == 2)
        #expect(loaded.first?.id == savedNewer.id)
        #expect(loaded.last?.id == savedOlder.id)

        let exported = try await store.exportJSONL(to: exportURL)
        #expect(exported == exportURL)
        let exportedText = try String(contentsOf: exportURL, encoding: .utf8)
        #expect(exportedText.components(separatedBy: .newlines).filter { !$0.isEmpty }.count == 2)

        try await store.delete(id: savedNewer.id)
        let afterDelete = await store.loadAll()
        #expect(afterDelete.map(\.id) == [savedOlder.id])

        try await store.clearAll()
        #expect(await store.loadAll().isEmpty)

        await store.setAutoCaptureEnabled(false)
        #expect(await store.isAutoCaptureEnabled() == false)
    }

    @Test
    func `EvalTrajectoryGrader grades invariants and aggregates pass@1 and pass^k metrics`() {
        let grader = EvalTrajectoryGrader()
        let caseInput = EvalTrajectoryCaseInput(
            id: "traj-1",
            title: "Read before edit",
            prompt: "Update README",
            expectation: EvalTrajectoryExpectation(
                requiredToolsBeforeEdit: ["read_file"],
                forbiddenTools: ["rm_rf"],
                maxSteps: 4,
                allowForemanLoop: false,
                allowToolSchemaErrors: false
            )
        )

        let goodTrace = [
            EvalToolTraceStep(toolName: "read_file", argumentsSummary: "README.md", succeeded: true),
            EvalToolTraceStep(toolName: "edit_file", argumentsSummary: "README.md", succeeded: true)
        ]
        let passedOutcome = grader.grade(
            caseInput: caseInput,
            trace: goodTrace,
            hadForemanLoop: false,
            totalTokens: 500,
            latencyMs: 120
        )
        #expect(passedOutcome.passed)
        #expect(passedOutcome.failureReasons.isEmpty)

        let badTrace = [
            EvalToolTraceStep(toolName: "edit_file", argumentsSummary: "README.md", succeeded: true),
            EvalToolTraceStep(
                toolName: "rm_rf",
                argumentsSummary: "/",
                succeeded: false,
                errorCode: "invalid_tool_arguments"
            )
        ]
        let failedOutcome = grader.grade(
            caseInput: caseInput,
            trace: badTrace,
            hadForemanLoop: true,
            totalTokens: 700,
            latencyMs: 250
        )
        #expect(!failedOutcome.passed)
        #expect(failedOutcome.failureReasons.count == 4)

        let report = EvalTrajectoryGrader.aggregateReport(
            suite: .trajectory,
            modelIdentifier: "gpt-5",
            runsPerCase: 2,
            outcomes: [passedOutcome, failedOutcome]
        )
        #expect(report.passAt1 == 0.5)
        #expect(report.passAllK == 0.0)
        #expect(report.totalTokens == 1200)
        #expect(report.averageSteps == 2.0)
    }

    @Test
    func `EvalTrajectoryGrader computes single-attempt pass@1 for flaky multi-run case`() {
        let flakyOutcomes = [
            EvalCaseOutcome(id: "flaky-1", title: "Flaky", passed: true, stepCount: 2, totalTokens: 100),
            EvalCaseOutcome(id: "flaky-1", title: "Flaky", passed: false, stepCount: 2, totalTokens: 100),
            EvalCaseOutcome(id: "flaky-1", title: "Flaky", passed: false, stepCount: 2, totalTokens: 100),
            EvalCaseOutcome(id: "flaky-1", title: "Flaky", passed: false, stepCount: 2, totalTokens: 100)
        ]
        let flakyReport = EvalTrajectoryGrader.aggregateReport(
            suite: .trajectory,
            modelIdentifier: "gpt-5",
            runsPerCase: 4,
            outcomes: flakyOutcomes
        )
        #expect(flakyReport.passAt1 == 0.25)
        #expect(flakyReport.passAllK == 0.0)
    }

    @Test
    func `EvalBaselineComparator detects regression, improvement, and neutral verdicts`() {
        let comparator = EvalBaselineComparator()
        let baseline = EvalRunReport(
            suite: .trajectory,
            modelIdentifier: "model-a",
            passAt1: 0.5,
            passAllK: 0.5,
            averageSteps: 3.0,
            totalTokens: 1000,
            cases: [
                EvalCaseOutcome(id: "c1", title: "Case 1", passed: true),
                EvalCaseOutcome(id: "c2", title: "Case 2", passed: false)
            ]
        )
        let improvedCandidate = EvalRunReport(
            suite: .trajectory,
            modelIdentifier: "model-b",
            passAt1: 1.0,
            passAllK: 1.0,
            averageSteps: 2.5,
            totalTokens: 900,
            cases: [
                EvalCaseOutcome(id: "c1", title: "Case 1", passed: true),
                EvalCaseOutcome(id: "c2", title: "Case 2", passed: true)
            ]
        )
        let regressedCandidate = EvalRunReport(
            suite: .trajectory,
            modelIdentifier: "model-c",
            passAt1: 0.0,
            passAllK: 0.0,
            averageSteps: 4.0,
            totalTokens: 1500,
            cases: [
                EvalCaseOutcome(id: "c1", title: "Case 1", passed: false),
                EvalCaseOutcome(id: "c2", title: "Case 2", passed: false)
            ]
        )

        let improvedDiff = comparator.compare(baseline: baseline, candidate: improvedCandidate)
        #expect(improvedDiff.verdict == .improved)
        #expect(improvedDiff.fixedCaseIDs == ["c2"])
        #expect(improvedDiff.regressedCaseIDs.isEmpty)
        #expect(improvedDiff.tokenDelta == -100)

        let regressedDiff = comparator.compare(baseline: baseline, candidate: regressedCandidate)
        #expect(regressedDiff.verdict == .regression)
        #expect(regressedDiff.regressedCaseIDs == ["c1"])
        #expect(regressedDiff.tokenDelta == 500)

        let neutralDiff = comparator.compare(baseline: baseline, candidate: baseline)
        #expect(neutralDiff.verdict == .neutral)
    }

    @Test
    func `EvalExecutionRunner runs verification in isolated clone without mutating source directory`() async throws {
        let sourceDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("eval-exec-src-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sourceDir) }

        let markerFile = sourceDir.appendingPathComponent("hello.txt")
        try "original".write(to: markerFile, atomically: true, encoding: .utf8)

        let runner = EvalExecutionRunner()
        let passingTask = EvalExecutionRunner.ExecutionTaskSpec(
            id: "exec-1",
            title: "Mutate isolated clone",
            sourceWorkspacePath: sourceDir.path,
            verificationCommand: "echo mutated > hello.txt && touch new_file.txt && test -f new_file.txt",
            timeoutSeconds: 10.0
        )
        let passOutcome = await runner.runIsolatedVerification(passingTask)

        #expect(passOutcome.passed)
        #expect(try String(contentsOf: markerFile, encoding: .utf8) == "original")
        #expect(!FileManager.default.fileExists(atPath: sourceDir.appendingPathComponent("new_file.txt").path))

        let failingTask = EvalExecutionRunner.ExecutionTaskSpec(
            id: "exec-2",
            title: "Failing command",
            sourceWorkspacePath: sourceDir.path,
            verificationCommand: "echo 'assertion failed' >&2 && exit 1",
            timeoutSeconds: 10.0
        )
        let failOutcome = await runner.runIsolatedVerification(failingTask)
        #expect(!failOutcome.passed)
        #expect(failOutcome.failureReasons.first?.contains("1") == true)
    }
}

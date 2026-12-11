// ABOUTME: PresentationStateTests/ABGuardAndAmbientStateTests.swift
// ROLE: Тесты состояния Auto-A/B Guard в SettingsStore, обратной совместимости ProjectResourceConfig и маршрутизации Ambient-событий.
// BOUNDARIES: Чистые @MainActor Swift Testing тесты с mock-портами без файлового I/O и сетевых вызовов.
// CONTEXT: Верифицирует SettingsStore, ProjectsStore, OrchestrationStore и WorkbenchEventDispatcher для Auto-A/B Guard и ambient-рутин.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("Auto-A/B Guard & Ambient Routine PresentationState")
@MainActor
struct ABGuardAndAmbientStateTests {
    @Test
    func `ProjectResourceConfig decodes legacy JSON without ambientRoutinePolicy as disabled`() throws {
        let projectID = UUID()
        let legacyJSON = """
        {
          "id": "\(projectID.uuidString)",
          "name": "Legacy Repo",
          "folderURI": "file:///tmp/legacy-repo",
          "rootDirectoryPath": "/tmp/legacy-repo",
          "capabilities": 1,
          "isWorkspaceOnly": true,
          "isTrusted": false,
          "updatedAt": 0
        }
        """
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(ProjectResourceConfig.self, from: data)
        #expect(decoded.id == projectID)
        #expect(decoded.ambientRoutinePolicy == .disabled)
        #expect(decoded.ambientRoutinePolicy.isEnabled == false)
        #expect(decoded.ambientRoutinePolicy.cooldownSeconds == AmbientRoutinePolicy.defaultCooldownSeconds)

        let clamped = AmbientRoutinePolicy(isEnabled: true, cooldownSeconds: 5)
        #expect(clamped.cooldownSeconds == AmbientRoutinePolicy.minCooldownSeconds)
    }

    @Test
    func `SettingsStore runs quick A/B regression check and promotes baseline via port`() async {
        let report = EvalRunReport(
            suite: .golden,
            modelIdentifier: "local-harness-guard",
            passAt1: 0.9,
            passAllK: 0.9,
            averageSteps: 1.5,
            totalTokens: 0,
            cases: [
                EvalCaseOutcome(id: "case-1", title: "Case 1", passed: true, stepCount: 1)
            ]
        )
        let expectedResult = HarnessABGuardResult(
            report: report,
            baselineDiff: EvalBaselineDiff(
                baselineModel: "local-harness-guard",
                candidateModel: "local-harness-guard",
                passAt1Delta: 0.1,
                fixedCaseIDs: ["case-1"],
                regressedCaseIDs: [],
                tokenDelta: 0,
                verdict: .improved
            ),
            hasBaseline: true,
            evaluatedCasesCount: 5,
            safetyBlockRate: 1.0
        )

        var promotedReport: EvalRunReport?
        let port = SettingsActionPort(
            runQuickABRegressionCheck: { expectedResult },
            promoteCurrentEvalToBaseline: { savedReport in
                promotedReport = savedReport
            }
        )
        let store = SettingsStore(port: port)

        await store.runQuickABRegressionCheck()
        #expect(store.isRunningABGuard == false)
        #expect(store.latestABGuardResult == expectedResult)
        #expect(store.baselinePromotedAt == nil)

        await store.promoteCurrentEvalToBaseline()
        #expect(promotedReport == report)
        #expect(store.baselinePromotedAt != nil)

        await store.runQuickABRegressionCheck()
        #expect(store.baselinePromotedAt == nil)
    }

    @Test
    func `WorkbenchEventDispatcher reduces ambientRoutineStatusChanged into OrchestrationStore`() {
        let projectID = UUID()
        let orchestration = OrchestrationStore()
        let container = WorkbenchStateContainer(orchestration: orchestration)
        let status = AmbientRoutineStatus(
            projectID: projectID,
            state: .driftDetected,
            driftSummary: "Stale snapshot",
            lastCheckedAt: Date()
        )

        container.dispatcher.reduce(.ambientRoutineStatusChanged(projectID: projectID, status: status))

        #expect(orchestration.ambientRoutineStatusByProjectID[projectID] == status)
        #expect(orchestration.telemetryState.ambientRoutineStatusByProjectID[projectID] == status)

        orchestration.removeAmbientRoutineStatus(for: projectID)
        #expect(orchestration.ambientRoutineStatusByProjectID[projectID] == nil)
    }
}

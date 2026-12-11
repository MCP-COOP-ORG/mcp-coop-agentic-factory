// ABOUTME: EngineRuntimeTests/AmbientRoutineSchedulerTests.swift
// ROLE: Оффлайн-тесты планировщика AmbientRoutineScheduler (opt-in, ContinuousClock cooldown, active turn pause, shutdown).
// BOUNDARIES: Изолированные temp-директории и mock-замыкания; ноль сетевых вызовов и реального AgentKernel.
// CONTEXT: Проверяет строгие гарантии безопасности, ограничение параллелизма и отсутствие утечек задач.

import Domain
@testable import EngineRuntime
import Foundation
import Testing

private actor AmbientEventRecorder {
    private(set) var statuses: [AmbientRoutineStatus] = []
    private(set) var checkCount = 0
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []

    func recordStatus(_ status: AmbientRoutineStatus) {
        statuses.append(status)
        let count = statuses.count
        var remaining: [(Int, CheckedContinuation<Void, Never>)] = []
        for (targetCount, continuation) in waiters {
            if count >= targetCount {
                continuation.resume()
            } else {
                remaining.append((targetCount, continuation))
            }
        }
        waiters = remaining
    }

    func waitForStatusCount(_ count: Int) async {
        if statuses.count >= count {
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append((count, continuation))
        }
    }

    func incrementCheckCount() {
        checkCount += 1
    }
}

@Suite("AmbientRoutineScheduler Behavior & Safety")
struct AmbientRoutineSchedulerTests {
    @Test
    func `Disabled policy never executes drift check and emits idle status`() async {
        let recorder = AmbientEventRecorder()
        let projectID = UUID()
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ambient-disabled-\(projectID.uuidString)", isDirectory: true)

        let scheduler = AmbientRoutineScheduler(
            isUserTurnActive: { false },
            runDriftCheck: { _ in
                await recorder.incrementCheckCount()
                return AmbientRoutineDriftCheckResult(isDriftDetected: false)
            },
            onStatusChanged: { _, status in
                await recorder.recordStatus(status)
            }
        )

        await scheduler.scheduleCheck(
            projectID: projectID,
            projectRootURL: projectURL,
            policy: .disabled
        )

        #expect(await recorder.checkCount == 0)
        let recorded = await recorder.statuses
        #expect(recorded.last?.state == .idle)
        await scheduler.shutdown()
    }

    @Test
    func `Cooldown blocks repeated execution within ContinuousClock window`() async {
        let recorder = AmbientEventRecorder()
        let projectID = UUID()
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ambient-cooldown-\(projectID.uuidString)", isDirectory: true)
        let policy = AmbientRoutinePolicy(isEnabled: true, cooldownSeconds: 300)

        let scheduler = AmbientRoutineScheduler(
            isUserTurnActive: { false },
            runDriftCheck: { _ in
                await recorder.incrementCheckCount()
                return AmbientRoutineDriftCheckResult(isDriftDetected: true, summary: "Stale snapshot")
            },
            onStatusChanged: { _, status in
                await recorder.recordStatus(status)
            }
        )

        await scheduler.scheduleCheck(projectID: projectID, projectRootURL: projectURL, policy: policy)
        await recorder.waitForStatusCount(2)
        #expect(await recorder.checkCount == 1)

        await scheduler.scheduleCheck(projectID: projectID, projectRootURL: projectURL, policy: policy)
        #expect(await recorder.checkCount == 1)

        let statuses = await recorder.statuses
        #expect(statuses.map(\.state) == [.running, .driftDetected])
        #expect(statuses.last?.driftSummary == "Stale snapshot")
        await scheduler.shutdown()
    }

    @Test
    func `Active user turn pauses ambient routine without running check`() async {
        let recorder = AmbientEventRecorder()
        let projectID = UUID()
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ambient-active-turn-\(projectID.uuidString)", isDirectory: true)
        let policy = AmbientRoutinePolicy(isEnabled: true, cooldownSeconds: 60)

        let scheduler = AmbientRoutineScheduler(
            isUserTurnActive: { true },
            runDriftCheck: { _ in
                await recorder.incrementCheckCount()
                return AmbientRoutineDriftCheckResult(isDriftDetected: false)
            },
            onStatusChanged: { _, status in
                await recorder.recordStatus(status)
            }
        )

        await scheduler.scheduleCheck(projectID: projectID, projectRootURL: projectURL, policy: policy)

        #expect(await recorder.checkCount == 0)
        let statuses = await recorder.statuses
        #expect(statuses.last?.state == .pausedForActiveTurn)
        await scheduler.shutdown()
    }

    @Test
    func `Cancel and shutdown terminate running routines cleanly without dangling tasks`() async {
        let recorder = AmbientEventRecorder()
        let projectID = UUID()
        let secondProjectID = UUID()
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ambient-cancel-\(projectID.uuidString)", isDirectory: true)
        let policy = AmbientRoutinePolicy(isEnabled: true, cooldownSeconds: 60)

        let scheduler = AmbientRoutineScheduler(
            isUserTurnActive: { false },
            runDriftCheck: { _ in
                await recorder.incrementCheckCount()
                try? await Task.sleep(for: .seconds(5))
                return AmbientRoutineDriftCheckResult(isDriftDetected: false)
            },
            onStatusChanged: { _, status in
                await recorder.recordStatus(status)
            }
        )

        await scheduler.scheduleCheck(projectID: projectID, projectRootURL: projectURL, policy: policy)
        await Task.yield()
        await scheduler.cancel(projectID: projectID)

        await scheduler.scheduleCheck(projectID: secondProjectID, projectRootURL: projectURL, policy: policy)
        await Task.yield()
        await scheduler.shutdown()

        await scheduler.scheduleCheck(
            projectID: UUID(),
            projectRootURL: projectURL,
            policy: policy
        )
        #expect(await recorder.checkCount <= 2)
    }

    @Test
    func `Default context drift check detects missing snapshot and clean workspace accurately`() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ambient-drift-fs-\(UUID().uuidString)", isDirectory: true)
        let contextDir = tempRoot.appendingPathComponent(".context", isDirectory: true)
        let obsidianDir = contextDir.appendingPathComponent(".obsidian", isDirectory: true)
        try FileManager.default.createDirectory(at: obsidianDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let indexURL = contextDir.appendingPathComponent("index.md", isDirectory: false)
        try Data("# Context Index\n".utf8).write(to: indexURL)

        let missingSnapshot = AmbientRoutineScheduler.defaultContextDriftCheck(projectRootURL: tempRoot)
        #expect(missingSnapshot.isDriftDetected == true)

        let snapshotURL = obsidianDir.appendingPathComponent("scan-snapshot.json", isDirectory: false)
        try Data("{}".utf8).write(to: snapshotURL)

        let cleanResult = AmbientRoutineScheduler.defaultContextDriftCheck(projectRootURL: tempRoot)
        #expect(cleanResult.isDriftDetected == false)
    }
}

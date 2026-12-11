// ABOUTME: EngineRuntimeTests/SpeculativeRaceOrchestratorTests.swift
// ROLE: Офлайн-тесты SpeculativeRaceOrchestrator (APFS CoW, zero-leak уборка, отмена) и ParallelAuthorBuildGate.
// BOUNDARIES: Без сетевых запросов и без GUI; использует изолированные временные директории на диске.
// CONTEXT: Верифицирует инварианты изоляции, атомарного применения победителя, zero repo pollution и очистки клонов.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("SpeculativeRaceOrchestrator & ParallelAuthorBuildGate")
struct SpeculativeRaceOrchestratorTests {
    private enum Fixtures {
        static let initialFileName = "README.md"
        static let initialFileContent = "initial\n"
        static let candidateAFileName = "alpha.txt"
        static let candidateAContent = "from candidate A\n"
        static let candidateBFileName = "beta.txt"
        static let candidateBContent = "from candidate B\n"
        static let modelNameA = "Model-A"
        static let modelNameB = "Model-B"
        static let promptSummary = "Implement feature X"
        static let buildCommand = "swift build --package-path Packages/AgenticFactoryKit"
        static let cloneWaitMilliseconds = 500
        static let expectedCandidateCount = 2
    }

    private struct RaceTestWorkspace {
        let rootURL: URL
        let liveWorkspaceURL: URL
        let shadowRootURL: URL
        let dryRunService: ShadowWorkspaceDryRunService

        static func make() throws -> RaceTestWorkspace {
            let rootURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("speculative-race-tests-\(UUID().uuidString)", isDirectory: true)
            let liveWorkspaceURL = rootURL.appendingPathComponent("live-repo", isDirectory: true)
            let shadowRootURL = rootURL.appendingPathComponent("shadow-store", isDirectory: true)
            try FileManager.default.createDirectory(at: liveWorkspaceURL, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: shadowRootURL, withIntermediateDirectories: true)
            try Fixtures.initialFileContent.write(
                to: liveWorkspaceURL.appendingPathComponent(Fixtures.initialFileName),
                atomically: true,
                encoding: .utf8
            )
            let dryRunService = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRootURL)
            return RaceTestWorkspace(
                rootURL: rootURL,
                liveWorkspaceURL: liveWorkspaceURL,
                shadowRootURL: shadowRootURL,
                dryRunService: dryRunService
            )
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: rootURL)
        }

        func shadowRootDirectoryEntryCount() -> Int {
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: shadowRootURL,
                includingPropertiesForKeys: nil
            )) ?? []
            return contents.count
        }
    }

    @Test
    func `startRace создаёт 2 изолированных клона и выбирает победителя по верификации и судье`() async throws {
        let workspace = try RaceTestWorkspace.make()
        defer { workspace.cleanup() }

        let publishedBox = MutexBox<[SpeculativeRaceStatus]>([])
        let orchestrator = SpeculativeRaceOrchestrator(shadowDryRunService: workspace.dryRunService) { _, outcome in
            publishedBox.withLock { $0.append(outcome.status) }
        }
        let sessionID = UUID()

        let outcome = try await orchestrator.startRace(
            sessionID: sessionID,
            liveWorkspaceRootURL: workspace.liveWorkspaceURL,
            promptSummary: Fixtures.promptSummary,
            hooks: SpeculativeRaceRunHooks(
                candidateRunner: { label, shadowRootURL in
                    let fileName = label == "A" ? Fixtures.candidateAFileName : Fixtures.candidateBFileName
                    let content = label == "A" ? Fixtures.candidateAContent : Fixtures.candidateBContent
                    try content.write(
                        to: shadowRootURL.appendingPathComponent(fileName),
                        atomically: true,
                        encoding: .utf8
                    )
                    return SpeculativeRaceCandidateExecutionResult(
                        modelDisplayName: label == "A" ? Fixtures.modelNameA : Fixtures.modelNameB,
                        executedTier: .seatbeltProcess,
                        totalTokens: label == "A" ? 120 : 180
                    )
                },
                verificationRunner: { shadowRootURL in
                    let hasBeta = FileManager.default.fileExists(
                        atPath: shadowRootURL.appendingPathComponent(Fixtures.candidateBFileName).path
                    )
                    return hasBeta ? .passed : .failed
                },
                judgeScorer: { label, _, _ in
                    label == "A" ? 0.95 : 0.80
                }
            )
        )

        #expect(outcome.status == .readyForReview)
        #expect(outcome.candidates.count == Fixtures.expectedCandidateCount)
        let candidateA = try #require(outcome.candidates.first(where: { $0.label == "A" }))
        let candidateB = try #require(outcome.candidates.first(where: { $0.label == "B" }))
        #expect(outcome.recommendedCandidateID == candidateB.id)
        #expect(candidateA.verificationStatus == .failed)
        #expect(candidateB.verificationStatus == .passed)
        #expect(publishedBox.read { $0 } == [.running, .readyForReview])

        // Живой воркспейс не мутирован до applyWinner
        #expect(!FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(Fixtures.candidateAFileName).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(Fixtures.candidateBFileName).path
        ))
    }

    @Test
    func `applyWinner переносит дельту победителя, удаляет оба клона и не создаёт .mcp-coop в проекте`() async throws {
        let workspace = try RaceTestWorkspace.make()
        defer { workspace.cleanup() }

        let orchestrator = SpeculativeRaceOrchestrator(shadowDryRunService: workspace.dryRunService)
        let sessionID = UUID()

        let outcome = try await orchestrator.startRace(
            sessionID: sessionID,
            liveWorkspaceRootURL: workspace.liveWorkspaceURL,
            promptSummary: Fixtures.promptSummary,
            hooks: SpeculativeRaceRunHooks(candidateRunner: { label, shadowRootURL in
                let fileName = label == "A" ? Fixtures.candidateAFileName : Fixtures.candidateBFileName
                let content = label == "A" ? Fixtures.candidateAContent : Fixtures.candidateBContent
                try content.write(
                    to: shadowRootURL.appendingPathComponent(fileName),
                    atomically: true,
                    encoding: .utf8
                )
                return SpeculativeRaceCandidateExecutionResult(modelDisplayName: label)
            })
        )
        let candidateB = try #require(outcome.candidates.first(where: { $0.label == "B" }))

        let appliedDelta = try await orchestrator.applyWinner(raceID: outcome.raceID, candidateID: candidateB.id)
        #expect(appliedDelta.createdRelativePaths == [Fixtures.candidateBFileName])

        #expect(FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(Fixtures.candidateBFileName).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(Fixtures.candidateAFileName).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(".mcp-coop").path
        ))
        #expect(workspace.shadowRootDirectoryEntryCount() == 0)
    }

    @Test
    func `discardRace удаляет оба клона и оставляет живой воркспейс нетронутым`() async throws {
        let workspace = try RaceTestWorkspace.make()
        defer { workspace.cleanup() }

        let orchestrator = SpeculativeRaceOrchestrator(shadowDryRunService: workspace.dryRunService)
        let outcome = try await orchestrator.startRace(
            sessionID: UUID(),
            liveWorkspaceRootURL: workspace.liveWorkspaceURL,
            promptSummary: Fixtures.promptSummary,
            hooks: SpeculativeRaceRunHooks(candidateRunner: { label, shadowRootURL in
                try "edit-\(label)".write(
                    to: shadowRootURL.appendingPathComponent(Fixtures.candidateAFileName),
                    atomically: true,
                    encoding: .utf8
                )
                return SpeculativeRaceCandidateExecutionResult(modelDisplayName: label)
            })
        )
        #expect(workspace.shadowRootDirectoryEntryCount() > 0)

        await orchestrator.discardRace(raceID: outcome.raceID)
        #expect(workspace.shadowRootDirectoryEntryCount() == 0)
        #expect(!FileManager.default.fileExists(
            atPath: workspace.liveWorkspaceURL.appendingPathComponent(Fixtures.candidateAFileName).path
        ))
    }

    @Test
    func `Отмена задачи и cleanupAllActiveRaces гарантированно очищают все временные CoW-клоны`() async throws {
        let workspace = try RaceTestWorkspace.make()
        defer { workspace.cleanup() }

        let orchestrator = SpeculativeRaceOrchestrator(shadowDryRunService: workspace.dryRunService)
        let startedCountBox = MutexBox<Int>(0)

        let runningTask = Task {
            try await orchestrator.startRace(
                sessionID: UUID(),
                liveWorkspaceRootURL: workspace.liveWorkspaceURL,
                promptSummary: Fixtures.promptSummary,
                hooks: SpeculativeRaceRunHooks(candidateRunner: { label, _ in
                    startedCountBox.withLock { $0 += 1 }
                    try await Task.sleep(for: .milliseconds(Fixtures.cloneWaitMilliseconds))
                    return SpeculativeRaceCandidateExecutionResult(modelDisplayName: label)
                })
            )
        }

        while startedCountBox.read({ $0 }) < Fixtures.expectedCandidateCount {
            await Task.yield()
        }
        #expect(workspace.shadowRootDirectoryEntryCount() > 0)
        runningTask.cancel()
        _ = await runningTask.result
        #expect(workspace.shadowRootDirectoryEntryCount() == 0)

        _ = try await orchestrator.startRace(
            sessionID: UUID(),
            liveWorkspaceRootURL: workspace.liveWorkspaceURL,
            promptSummary: Fixtures.promptSummary,
            hooks: SpeculativeRaceRunHooks(candidateRunner: { label, _ in
                SpeculativeRaceCandidateExecutionResult(modelDisplayName: label)
            })
        )
        #expect(workspace.shadowRootDirectoryEntryCount() > 0)
        await orchestrator.cleanupAllActiveRaces()
        #expect(workspace.shadowRootDirectoryEntryCount() == 0)
    }

    @Test
    func `ParallelAuthorBuildGate разрешает билд при дизъюнктных CoW-корнях и блокирует в shared workspace`() async {
        let sessionID = UUID()
        let disjointGate = ParallelAuthorBuildGate(
            activeWriteAgentCountProvider: { _ in 2 },
            activeWriteWorkspaceRootsProvider: { _ in
                ["/tmp/shadow/race-1/A", "/tmp/shadow/race-1/B"]
            }
        )
        let disjointDecision = await disjointGate.evaluate(
            commandLine: Fixtures.buildCommand,
            sessionID: sessionID,
            workspaceRootPath: "/tmp/shadow/race-1/A"
        )
        #expect(disjointDecision == .allow)

        let sharedGate = ParallelAuthorBuildGate(
            activeWriteAgentCountProvider: { _ in 2 },
            activeWriteWorkspaceRootsProvider: { _ in
                ["/tmp/shared-workspace", "/tmp/shared-workspace"]
            }
        )
        let sharedDecision = await sharedGate.evaluate(
            commandLine: Fixtures.buildCommand,
            sessionID: sessionID,
            workspaceRootPath: "/tmp/shared-workspace"
        )
        if case .block = sharedDecision {
            #expect(true)
        } else {
            Issue.record("Expected shared workspace parallel build to be blocked")
        }

        let emptyRootsFallbackGate = ParallelAuthorBuildGate(
            activeWriteAgentCountProvider: { _ in 2 },
            activeWriteWorkspaceRootsProvider: { _ in [] }
        )
        let fallbackDecision = await emptyRootsFallbackGate.evaluate(
            commandLine: Fixtures.buildCommand,
            sessionID: sessionID,
            workspaceRootPath: "/tmp/shared-workspace"
        )
        if case .block = fallbackDecision {
            #expect(true)
        } else {
            Issue.record("Expected empty roots fallback to block when 2+ write agents are active")
        }
    }
}

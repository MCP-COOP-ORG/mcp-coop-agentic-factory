// ABOUTME: PresentationStateTests/SpeculativeRaceStateTests.swift
// ROLE: Тесты состояния спекулятивной гонки в SourceControlStore, WorkbenchEventDispatcher и PromptComposerStore.
// BOUNDARIES: Чистые @MainActor юнит-тесты без файлового I/O, SwiftUI и реальных LLM-вызовов.
// CONTEXT: Верифицирует изоляцию сессий S1/S2, переключение кандидатов, Apply/Discard и тогл Race 2x / /race.

import CommonFoundation
import Domain
import Foundation
import PresentationState
import Testing

@Suite("Speculative Race PresentationState & Composer Flows")
struct SpeculativeRaceStateTests {
    private enum Fixtures {
        static let fileA = "Sources/A.swift"
        static let fileB = "Sources/B.swift"
        static let racePrompt = "/race fix bug"
        static let expectedStrippedPrompt = "fix bug"
    }

    @MainActor
    @Test
    func `Изоляция сессий S1 -> S2: applySpeculativeRaceOutcome игнорирует события неактивной сессии`() {
        let sessionOne = UUID()
        let sessionTwo = UUID()
        let store = SourceControlStore(activeSessionID: sessionOne)

        let outcomeForTwo = makeSampleRaceOutcome(sessionID: sessionTwo)
        store.applySpeculativeRaceOutcome(outcomeForTwo, for: sessionTwo)
        #expect(store.activeRaceOutcome == nil)
        #expect(store.selectedRaceCandidateID == nil)

        let outcomeForOne = makeSampleRaceOutcome(sessionID: sessionOne)
        store.applySpeculativeRaceOutcome(outcomeForOne, for: sessionOne)
        #expect(store.activeRaceOutcome == outcomeForOne)
        #expect(store.selectedRaceCandidateID == outcomeForOne.recommendedCandidateID)
    }

    @MainActor
    @Test
    func `selectRaceCandidate, applySelectedRaceWinner и discardActiveRace обновляют стор через порт`() async {
        let sessionID = UUID()
        let raceOutcome = makeSampleRaceOutcome(sessionID: sessionID)
        let candidateA = raceOutcome.candidates[0]
        let candidateB = raceOutcome.candidates[1]

        let appliedCalls = MutexBox<[(UUID, UUID)]>([])
        let discardedCalls = MutexBox<[UUID]>([])

        let diffForA = makeSampleDiffDocument(path: Fixtures.fileA)
        let diffForB = makeSampleDiffDocument(path: Fixtures.fileB)

        let port = SourceControlActionPort(
            applyRaceWinner: { _, raceID, candidateID in
                appliedCalls.withLock { $0.append((raceID, candidateID)) }
                return .previewSample
            },
            discardRace: { _, raceID in
                discardedCalls.withLock { $0.append(raceID) }
            },
            loadRaceCandidateDiff: { _, _, candidateID in
                candidateID == candidateA.id ? diffForA : diffForB
            }
        )

        let store = SourceControlStore(activeSessionID: sessionID, port: port)
        store.applySpeculativeRaceOutcome(raceOutcome, for: sessionID)
        #expect(store.selectedRaceCandidateID == candidateB.id)

        await store.selectRaceCandidate(id: candidateA.id)
        #expect(store.selectedRaceCandidateID == candidateA.id)
        #expect(store.activeDiffDocument == diffForA)

        await store.applySelectedRaceWinner()
        #expect(appliedCalls.read { $0 }.count == 1)
        #expect(appliedCalls.read { $0 }.first?.1 == candidateA.id)
        #expect(store.activeRaceOutcome == nil)
        #expect(store.selectedRaceCandidateID == nil)
        #expect(store.activeDiffDocument == nil)
        #expect(store.changedFiles.count == SourceControlSnapshot.previewSample.changedFiles.count)

        store.applySpeculativeRaceOutcome(raceOutcome, for: sessionID)
        await store.discardActiveRace()
        #expect(discardedCalls.read { $0 } == [raceOutcome.raceID])
        #expect(store.activeRaceOutcome == nil)
        #expect(store.selectedRaceCandidateID == nil)
    }

    @MainActor
    @Test
    func `WorkbenchEventDispatcher открывает модалку shadowDryRunReview при readyForReview`() {
        let sessionID = UUID()
        let modalRouter = ModalRouter()
        let sourceControl = SourceControlStore(activeSessionID: sessionID)
        let dispatcher = WorkbenchEventDispatcher(
            modalRouter: modalRouter,
            sourceControl: sourceControl
        )
        let outcome = makeSampleRaceOutcome(sessionID: sessionID, status: .readyForReview)

        dispatcher.reduce(.speculativeRaceUpdated(sessionID: sessionID, outcome: outcome))

        #expect(sourceControl.activeRaceOutcome == outcome)
        #expect(modalRouter.activeSheet == .shadowDryRunReview(sessionID: sessionID))
    }

    @MainActor
    @Test
    func `PromptComposerStore сбрасывает Race 2x в Scratch и парсит префикс /race`() {
        let composer = PromptComposerStore()
        #expect(!composer.isProjectWorkspaceActive)
        #expect(!composer.isRaceModeEnabled)

        // В Scratch тогл Race 2x не включается, а /race снимает префикс без включения гонки
        composer.toggleRaceMode()
        #expect(!composer.isRaceModeEnabled)
        composer.updateDraftText(Fixtures.racePrompt)
        let scratchSubmission = composer.consumeSubmission()
        #expect(scratchSubmission?.prompt == Fixtures.expectedStrippedPrompt)
        #expect(scratchSubmission?.isRaceModeEnabled == false)

        // В проектном воркспейсе /race и тогл Race 2x включают режим гонки
        composer.setProjectWorkspaceActive(true)
        composer.updateDraftText(Fixtures.racePrompt)
        let projectSlashSubmission = composer.consumeSubmission()
        #expect(projectSlashSubmission?.prompt == Fixtures.expectedStrippedPrompt)
        #expect(projectSlashSubmission?.isRaceModeEnabled == true)

        composer.toggleRaceMode()
        #expect(composer.isRaceModeEnabled)
        composer.updateDraftText("Refactor module")
        let toggledSubmission = composer.consumeSubmission()
        #expect(toggledSubmission?.isRaceModeEnabled == true)

        // Переключение обратно в Scratch автоматически сбрасывает тогл
        composer.setProjectWorkspaceActive(false)
        #expect(!composer.isRaceModeEnabled)
    }

    private func makeSampleRaceOutcome(
        sessionID: UUID,
        status: SpeculativeRaceStatus = .readyForReview
    ) -> SpeculativeRaceOutcome {
        let idA = UUID()
        let idB = UUID()
        let candidateA = SpeculativeRaceCandidateResult(
            id: idA,
            label: "A",
            modelDisplayName: "Model A",
            delta: ShadowExecutionDelta(
                id: idA,
                sessionID: sessionID,
                commandLine: "race",
                executedTier: .seatbeltProcess,
                shadowRootPath: "/tmp/shadow/A",
                createdRelativePaths: [Fixtures.fileA]
            ),
            verificationStatus: .skipped,
            judgeScore: 0.5,
            totalTokens: 100
        )
        let candidateB = SpeculativeRaceCandidateResult(
            id: idB,
            label: "B",
            modelDisplayName: "Model B",
            delta: ShadowExecutionDelta(
                id: idB,
                sessionID: sessionID,
                commandLine: "race",
                executedTier: .seatbeltProcess,
                shadowRootPath: "/tmp/shadow/B",
                createdRelativePaths: [Fixtures.fileB]
            ),
            verificationStatus: .passed,
            judgeScore: 1.0,
            totalTokens: 150
        )
        return SpeculativeRaceOutcome(
            raceID: UUID(),
            sessionID: sessionID,
            candidates: [candidateA, candidateB],
            recommendedCandidateID: idB,
            status: status
        )
    }

    private func makeSampleDiffDocument(path: String) -> AgentFileDiffDocument {
        let fileItem = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: (path as NSString).lastPathComponent,
            kind: .added,
            addedLines: 1,
            deletedLines: 0
        )
        return AgentFileDiffDocument.build(
            for: fileItem,
            oldLines: [],
            newLines: ["// sample"]
        )
    }
}

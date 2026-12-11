// ABOUTME: PresentationStateTests/ProjectLessonsStateTests.swift
// ROLE: Модульные тесты управления эпизодическими уроками в OrchestrationStore и маршрутизации через WorkbenchEventDispatcher.
// BOUNDARIES: Чистые @MainActor Swift Testing тесты с mock-портами без файлового I/O и UI.
// CONTEXT: Верифицирует propose/approve/dismiss/delete, защиту от гонок смены сессии и обработку .lessonCandidateProposed.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("ProjectLessons PresentationState & WorkbenchEventDispatcher")
@MainActor
struct ProjectLessonsStateTests {
    private enum Fixtures {
        static let sessionA = UUID(uuidString: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa") ?? UUID()
        static let sessionB = UUID(uuidString: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb") ?? UUID()
        static let projectID = UUID(uuidString: "cccccccc-cccc-4ccc-8ccc-cccccccccccc") ?? UUID()
    }

    @Test
    func `OrchestrationStore поддерживает propose, approve, dismiss и delete с обновлением списков`() async {
        var storage: [ProjectLessonRecord] = []
        let port = OrchestrationActionPort(harness: HarnessActionPort(
            loadProjectLessons: { _ in storage },
            proposeProjectLesson: { _, candidate in
                var normalized = candidate
                normalized.status = .pendingReview
                storage.append(normalized)
                return storage
            },
            updateProjectLessonStatus: { _, lessonID, status in
                if let idx = storage.firstIndex(where: { $0.id == lessonID }) {
                    storage[idx].status = status
                }
                return storage
            },
            deleteProjectLesson: { _, lessonID in
                storage.removeAll { $0.id == lessonID }
                return storage
            }
        ))

        let store = OrchestrationStore(activeSessionID: Fixtures.sessionA, port: port)
        let candidate = ProjectLessonRecord(
            title: "Use ThemePalette",
            guardrailRule: "Never hardcode SwiftUI Color literals",
            source: .userFlagged,
            status: .pendingReview
        )

        await store.proposeProjectLesson(candidate)
        #expect(store.harnessState.pendingProjectLessons.count == 1)
        #expect(store.harnessState.activeProjectLessons.isEmpty)

        await store.approveProjectLesson(id: candidate.id)
        #expect(store.harnessState.pendingProjectLessons.isEmpty)
        #expect(store.harnessState.activeProjectLessons.count == 1)
        #expect(store.harnessState.activeProjectLessons.first?.id == candidate.id)

        await store.dismissProjectLesson(id: candidate.id)
        #expect(store.harnessState.activeProjectLessons.isEmpty)
        #expect(store.harnessState.projectLessons.first?.status == .dismissed)

        await store.deleteProjectLesson(id: candidate.id)
        #expect(store.harnessState.projectLessons.isEmpty)
    }

    @Test
    func `WorkbenchEventDispatcher маршрутизирует .proposeProjectLesson и .lessonCandidateProposed в OrchestrationStore`(
    ) async {
        var proposedList: [ProjectLessonRecord] = []
        let orchestrationPort = OrchestrationActionPort(harness: HarnessActionPort(
            proposeProjectLesson: { _, candidate in
                proposedList.append(candidate)
                return proposedList
            }
        ))
        let orchestration = OrchestrationStore(
            activeSessionID: Fixtures.sessionA,
            port: orchestrationPort
        )
        let context = AppWorkspaceContext(
            selectedProjectID: Fixtures.projectID,
            selectedSessionID: Fixtures.sessionA
        )
        let container = WorkbenchStateContainer(
            orchestration: orchestration,
            context: context
        )

        let logCandidate = ProjectLessonRecord(
            title: "Log flag",
            guardrailRule: "Check sandbox permissions before running tool",
            source: .userFlagged
        )
        container.dispatcher.dispatch(.proposeProjectLesson(
            sessionID: Fixtures.sessionA,
            candidate: logCandidate
        ))
        await Task.yield()

        let runtimeCandidate = ProjectLessonRecord(
            title: "Foreman abort",
            guardrailRule: "Inspect schema before retrying failed call",
            source: .foremanAbort
        )
        container.dispatcher.reduce(.lessonCandidateProposed(
            sessionID: Fixtures.sessionA,
            candidate: runtimeCandidate
        ))
        await Task.yield()

        let unrelatedCandidate = ProjectLessonRecord(
            title: "Other session",
            guardrailRule: "Should not enter active session state",
            source: .verifierReject
        )
        container.dispatcher.reduce(.lessonCandidateProposed(
            sessionID: Fixtures.sessionB,
            candidate: unrelatedCandidate
        ))
        await Task.yield()

        #expect(orchestration.harnessState.pendingProjectLessons.count == 2)
        #expect(orchestration.harnessState.projectLessons.contains(where: { $0.id == logCandidate.id }))
        #expect(orchestration.harnessState.projectLessons.contains(where: { $0.id == runtimeCandidate.id }))
        #expect(!orchestration.harnessState.projectLessons.contains(where: { $0.id == unrelatedCandidate.id }))
    }

    @Test
    func `Монотонный lessonsGeneration отбрасывает устаревший refresh и очищает уроки при смене сессии`() async {
        let staleLesson = ProjectLessonRecord(
            title: "Stale",
            guardrailRule: "Stale snapshot from slow refresh",
            source: .foremanAbort,
            status: .pendingReview
        )
        let freshLesson = ProjectLessonRecord(
            title: "Fresh",
            guardrailRule: "Freshly approved rule",
            source: .verifierReject,
            status: .active
        )
        var staleContinuation: CheckedContinuation<[ProjectLessonRecord], Never>?

        let port = OrchestrationActionPort(harness: HarnessActionPort(
            loadProjectLessons: { _ in
                await withCheckedContinuation { continuation in
                    staleContinuation = continuation
                }
            },
            updateProjectLessonStatus: { _, _, _ in [freshLesson] }
        ))

        let store = OrchestrationStore(activeSessionID: Fixtures.sessionA, port: port)
        let slowRefreshTask = Task {
            await store.refreshProjectLessons()
        }
        await Task.yield()

        await store.approveProjectLesson(id: freshLesson.id)
        #expect(store.harnessState.activeProjectLessons.map(\.id) == [freshLesson.id])

        staleContinuation?.resume(returning: [staleLesson])
        await slowRefreshTask.value
        #expect(store.harnessState.projectLessons.map(\.id) == [freshLesson.id])

        await store.loadOrchestration(for: Fixtures.sessionB)
        #expect(store.harnessState.projectLessons.isEmpty)
    }

    @Test
    func `Тумблер авто-инъекции уроков включён по умолчанию и переключается вручную`() {
        let store = OrchestrationStore(activeSessionID: Fixtures.sessionA, port: .noop)
        #expect(store.harnessState.isLearnedGuardrailsInjectionEnabled == true)

        store.setLearnedGuardrailsInjectionEnabled(false)
        #expect(store.harnessState.isLearnedGuardrailsInjectionEnabled == false)

        store.setLearnedGuardrailsInjectionEnabled(true)
        #expect(store.harnessState.isLearnedGuardrailsInjectionEnabled == true)
    }

    @Test
    func `WorkbenchEventDispatcher поддерживает полный цикл toggle proposeProjectLesson -> deleteProjectLesson`() async {
        var storage: [ProjectLessonRecord] = []
        let orchestrationPort = OrchestrationActionPort(harness: HarnessActionPort(
            proposeProjectLesson: { _, candidate in
                var normalized = candidate
                normalized.status = .pendingReview
                storage.append(normalized)
                return storage
            },
            deleteProjectLesson: { _, lessonID in
                storage.removeAll { $0.id == lessonID }
                return storage
            }
        ))
        let orchestration = OrchestrationStore(
            activeSessionID: Fixtures.sessionA,
            port: orchestrationPort
        )
        let context = AppWorkspaceContext(
            selectedProjectID: Fixtures.projectID,
            selectedSessionID: Fixtures.sessionA
        )
        let container = WorkbenchStateContainer(
            orchestration: orchestration,
            context: context
        )

        let candidate = ProjectLessonRecord(
            title: "Toggle from logs",
            guardrailRule: "Check permissions before writing",
            source: .userFlagged
        )
        container.dispatcher.dispatch(.proposeProjectLesson(sessionID: Fixtures.sessionA, candidate: candidate))
        await Task.yield()
        #expect(orchestration.harnessState.pendingProjectLessons.map(\.id) == [candidate.id])

        container.dispatcher.dispatch(.deleteProjectLesson(sessionID: Fixtures.sessionA, lessonID: candidate.id))
        await Task.yield()
        #expect(orchestration.harnessState.projectLessons.isEmpty)
    }
}

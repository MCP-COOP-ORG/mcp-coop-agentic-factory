// ABOUTME: PresentationStateTests/DiffIntentFeedbackStateTests.swift
// ROLE: Модульные тесты потоков DiffIntentMetadata, stale-await изоляции S1->S2 и submitDiffHunkFeedback через WorkbenchEventDispatcher.
// BOUNDARIES: Чистые @MainActor тесты без SwiftUI, AppKit и дискового I/O.
// CONTEXT: Верифицирует UDF-маршрутизацию фидбэка из Diff Viewer в PromptComposerStore и сессионную изоляцию SourceControlStore.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("DiffIntentFeedbackState")
struct DiffIntentFeedbackStateTests {
    private enum TestTokens {
        static let projectID = UUID(uuidString: "40000000-0000-4000-8000-000000000001") ?? UUID()
        static let sessionOne = UUID(uuidString: "40000000-0000-4000-8000-000000000002") ?? UUID()
        static let sessionTwo = UUID(uuidString: "40000000-0000-4000-8000-000000000003") ?? UUID()
        static let filePath = "Sources/FeatureSourceControl/DiffViewer.swift"
        static let handoffCode = "#H-2"
        static let moduleID = "mod-feature-source-control"
        static let userComment = "Extract helper to avoid nested conditionals"
        static let existingPrompt = "Keep previous instructions"
    }

    @Test
    @MainActor
    func `WorkbenchEventDispatcher маршрутизирует submitDiffHunkFeedback в PromptComposerStore и закрывает модалку`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionOne, projectID: TestTokens.projectID)
        container.promptComposer.switchSession(from: nil, to: TestTokens.sessionOne)
        container.promptComposer.bottomInputMode = .terminal
        container.modalRouter.present(.diffViewer(
            sessionID: TestTokens.sessionOne,
            initialFilePath: TestTokens.filePath
        ))

        let feedback = DiffHunkRejectionFeedback(
            relativePath: TestTokens.filePath,
            userComment: TestTokens.userComment,
            handoffCode: TestTokens.handoffCode,
            affectedModuleIDs: [TestTokens.moduleID]
        )

        container.dispatcher.dispatch(.submitDiffHunkFeedback(sessionID: TestTokens.sessionOne, feedback: feedback))

        #expect(container.modalRouter.activeSheet == nil)
        #expect(container.promptComposer.bottomInputMode == .prompt)
        #expect(container.promptComposer.draftText.contains(TestTokens.filePath))
        #expect(container.promptComposer.draftText.contains(TestTokens.handoffCode))
        #expect(container.promptComposer.draftText.contains(TestTokens.moduleID))
        #expect(container.promptComposer.draftText.contains(TestTokens.userComment))
    }

    @Test
    @MainActor
    func `Повторный фидбэк дописывается к существующему черновику без перезаписи`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionOne, projectID: TestTokens.projectID)
        container.promptComposer.switchSession(from: nil, to: TestTokens.sessionOne)
        container.promptComposer.updateDraftText(TestTokens.existingPrompt)

        let feedback = DiffHunkRejectionFeedback(
            relativePath: TestTokens.filePath,
            userComment: TestTokens.userComment
        )

        container.dispatcher.dispatch(.submitDiffHunkFeedback(sessionID: TestTokens.sessionOne, feedback: feedback))

        #expect(container.promptComposer.draftText.hasPrefix(TestTokens.existingPrompt))
        #expect(container.promptComposer.draftText.contains(TestTokens.userComment))
    }

    @Test
    @MainActor
    func `SourceControlStore защищён от устаревшего ответа S1 после переключения на S2`() async {
        let staleMetadata = DiffIntentMetadata(
            impact: DiffArchitecturalImpact(affectedModuleIDs: ["mod-stale"]),
            attributionsByPath: [:]
        )
        let freshMetadata = DiffIntentMetadata(
            impact: DiffArchitecturalImpact(affectedModuleIDs: ["mod-fresh"]),
            attributionsByPath: [:]
        )

        let port = SourceControlActionPort(
            loadDiffIntentMetadata: { sessionID, _ in
                if sessionID == TestTokens.sessionOne {
                    await Task.yield()
                    return staleMetadata
                }
                return freshMetadata
            }
        )

        let store = SourceControlStore(activeSessionID: TestTokens.sessionOne, port: port)
        let taskS1 = Task {
            await store.refreshDiffIntentMetadata(for: TestTokens.sessionOne, paths: [TestTokens.filePath])
        }
        await Task.yield()
        await store.scanChanges(sessionID: TestTokens.sessionTwo)
        #expect(store.diffIntentMetadata == .empty)

        await taskS1.value
        #expect(store.activeSessionID == TestTokens.sessionTwo)
        #expect(store.diffIntentMetadata == .empty)

        await store.refreshDiffIntentMetadata(for: TestTokens.sessionTwo, paths: [TestTokens.filePath])
        #expect(store.diffIntentMetadata == freshMetadata)

        store.clearActiveSession()
        #expect(store.diffIntentMetadata == .empty)
    }

    @Test
    @MainActor
    func `Пустой комментарий или путь в submitDiffHunkFeedback игнорируется без закрытия модалки`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionOne, projectID: TestTokens.projectID)
        container.promptComposer.switchSession(from: nil, to: TestTokens.sessionOne)
        container.modalRouter.present(.diffViewer(
            sessionID: TestTokens.sessionOne,
            initialFilePath: TestTokens.filePath
        ))

        let whitespaceComment = DiffHunkRejectionFeedback(relativePath: TestTokens.filePath, userComment: "   \n\t ")
        container.dispatcher.dispatch(.submitDiffHunkFeedback(
            sessionID: TestTokens.sessionOne,
            feedback: whitespaceComment
        ))

        let whitespacePath = DiffHunkRejectionFeedback(relativePath: "   ", userComment: TestTokens.userComment)
        container.dispatcher.dispatch(.submitDiffHunkFeedback(
            sessionID: TestTokens.sessionOne,
            feedback: whitespacePath
        ))

        #expect(container.promptComposer.draftText.isEmpty)
        #expect(container.modalRouter.activeSheet != nil)
    }

    @Test
    @MainActor
    func `Поздний ответ refreshDiffIntentMetadata внутри той же сессии не перезаписывает более свежий`() async {
        let olderMetadata = DiffIntentMetadata(
            impact: DiffArchitecturalImpact(affectedModuleIDs: ["mod-old"]),
            attributionsByPath: [:]
        )
        let newerMetadata = DiffIntentMetadata(
            impact: DiffArchitecturalImpact(affectedModuleIDs: ["mod-new"]),
            attributionsByPath: [:]
        )
        let secondPath = "Sources/FeatureSourceControl/Other.swift"

        let port = SourceControlActionPort(
            loadDiffIntentMetadata: { _, paths in
                if paths == [TestTokens.filePath] {
                    await Task.yield()
                    await Task.yield()
                    return olderMetadata
                }
                return newerMetadata
            }
        )

        let store = SourceControlStore(activeSessionID: TestTokens.sessionOne, port: port)
        let olderTask = Task {
            await store.refreshDiffIntentMetadata(for: TestTokens.sessionOne, paths: [TestTokens.filePath])
        }
        await Task.yield()
        await store.refreshDiffIntentMetadata(for: TestTokens.sessionOne, paths: [secondPath])
        #expect(store.diffIntentMetadata == newerMetadata)

        await olderTask.value
        #expect(store.diffIntentMetadata == newerMetadata)
    }
}

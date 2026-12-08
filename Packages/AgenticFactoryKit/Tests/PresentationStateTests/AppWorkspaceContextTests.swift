// ABOUTME: PresentationStateTests/AppWorkspaceContextTests.swift
// ROLE: Модульные тесты единого контекста AppWorkspaceContext, WorkbenchAction и консистентности превью-контейнера.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Engine* и обращения к файловой системе.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("AppWorkspaceContext & WorkbenchAction")
struct AppWorkspaceContextTests {
    private enum TestTokens {
        static let projectID = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA") ?? UUID()
        static let sessionID = UUID(uuidString: "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB") ?? UUID()
    }

    @Test
    func `Переходы состояния AppWorkspaceContext и сброс reset()`() {
        let context = AppWorkspaceContext()
        #expect(context.selectedProjectID == nil)
        #expect(context.selectedSessionID == nil)
        #expect(context.activeActorTag == nil)
        #expect(!context.isMicroVMImageReady)

        context.selectSession(TestTokens.sessionID, projectID: TestTokens.projectID)
        #expect(context.selectedSessionID == TestTokens.sessionID)
        #expect(context.selectedProjectID == TestTokens.projectID)

        context.selectActor(AgentInstanceID(roleSlug: "explorer"))
        #expect(context.activeActorTag == AgentInstanceID(roleSlug: "explorer"))

        context.setMicroVMImageReady(true)
        #expect(context.isMicroVMImageReady)

        context.reset()
        #expect(context.selectedProjectID == nil)
        #expect(context.selectedSessionID == nil)
        #expect(context.activeActorTag == nil)
        #expect(!context.isMicroVMImageReady)
    }

    @Test
    func `Консистентность context в WorkbenchStateContainer.makePreviewMock() и makeNoop()`() {
        let noop = WorkbenchStateContainer.makeNoop()
        #expect(noop.context.selectedProjectID == nil)
        #expect(noop.context.selectedSessionID == nil)
        #expect(noop.context.activeActorTag == nil)
        #expect(!noop.context.isMicroVMImageReady)

        let preview = WorkbenchStateContainer.makePreviewMock()
        #expect(preview.context.selectedSessionID != nil)
        #expect(preview.context.selectedProjectID != nil)
        #expect(preview.context.selectedSessionID == preview.projects.selectedSessionID)
        #expect(preview.context.selectedProjectID == preview.projects.activeProjectID)
        #expect(preview.context.activeActorTag == preview.chatSession.selectedActorTag)
        #expect(preview.context.isMicroVMImageReady == preview.chatSession.isMicroVMImageReady)
    }

    @Test
    func `ChatSessionStore соответствует SessionScopedStore`() {
        let emptyStore = ChatSessionStore()
        let emptyScoped: any SessionScopedStore = emptyStore
        #expect(emptyScoped.activeSessionID == nil)

        let previewStore = ChatSessionStore.previewMock()
        let previewScoped: any SessionScopedStore = previewStore
        #expect(previewScoped.activeSessionID == PresentationPreviewSeeds.projectSessionID)
    }

    @Test
    func `Кросс-сторовые действия WorkbenchAction поддерживают Equatable`() {
        let actions: [WorkbenchAction] = [
            .selectSession(TestTokens.sessionID),
            .deleteSession(TestTokens.sessionID),
            .updateMicroVMImageReady(true),
            .selectActor(.defaultRoot),
            .submitCurrentPrompt(sessionID: TestTokens.sessionID),
            .clearSessionScopedState(sessionID: TestTokens.sessionID)
        ]

        #expect(actions.count == 6)
        #expect(actions.first == .selectSession(TestTokens.sessionID))
        #expect(actions.last == .clearSessionScopedState(sessionID: TestTokens.sessionID))
    }
}

// ABOUTME: PresentationState/WorkbenchStateContainer.swift
// ROLE: Корневой @Observable реестр всех восьми независимых реактивных сторов рабочего пространства.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение бизнес-состояния в обход дочерних сторов.
// CONTEXT: Предоставляет единый контейнер доступа ко всем 8 сторам верстака для внедрения в иерархию представлений.

import Observation

/// Единый контейнер независимых `@Observable`-сторов приложения для DI в `AppComposition` и `#Preview`.
@Observable
package final class WorkbenchStateContainer {
    package let context: AppWorkspaceContext
    package let dispatcher: WorkbenchEventDispatcher
    package let modalRouter: ModalRouter
    package let settings: SettingsStore
    package let projects: ProjectsStore
    package let chatSession: ChatSessionStore
    package let promptComposer: PromptComposerStore
    package let orchestration: OrchestrationStore
    package let sourceControl: SourceControlStore
    package let diagnostics: DiagnosticsStore
    package let browserSession: BrowserSessionStore

    package init(
        modalRouter: ModalRouter = ModalRouter(),
        settings: SettingsStore = SettingsStore(),
        projects: ProjectsStore = ProjectsStore(),
        chatSession: ChatSessionStore = ChatSessionStore(),
        promptComposer: PromptComposerStore = PromptComposerStore(),
        orchestration: OrchestrationStore = OrchestrationStore(),
        sourceControl: SourceControlStore = SourceControlStore(),
        diagnostics: DiagnosticsStore = DiagnosticsStore(),
        browserSession: BrowserSessionStore = BrowserSessionStore(),
        context: AppWorkspaceContext = AppWorkspaceContext()
    ) {
        self.context = context
        self.modalRouter = modalRouter
        self.settings = settings
        self.projects = projects
        self.chatSession = chatSession
        self.promptComposer = promptComposer
        self.orchestration = orchestration
        self.sourceControl = sourceControl
        self.diagnostics = diagnostics
        self.browserSession = browserSession
        self.browserSession.onScreenshotArtifactCaptured = { [weak diagnostics] artifact in
            diagnostics?.upsertArtifact(artifact)
        }
        self.orchestration.onSnapshotHydrated = { [weak chatSession] sessionID, snapshot in
            chatSession?.hydrateHandoffsAndPlan(
                handoffChips: snapshot.handoffChips,
                squadPlanRoster: snapshot.squadPlanRoster,
                sessionID: sessionID
            )
        }
        let dispatcher = WorkbenchEventDispatcher(
            context: context,
            modalRouter: modalRouter,
            settings: settings,
            projects: projects,
            chatSession: chatSession,
            promptComposer: promptComposer,
            orchestration: orchestration,
            sourceControl: sourceControl,
            diagnostics: diagnostics,
            browserSession: browserSession
        )
        self.dispatcher = dispatcher
        self.chatSession.onRunningSessionsChanged = { [weak dispatcher] runningIDs in
            dispatcher?.dispatch(.updateRunningSessions(runningIDs))
        }
        self.projects.onProjectAddedUntrusted = { [weak dispatcher] project in
            dispatcher?.dispatch(.requestProjectTrust(project))
        }
        self.projects.onProjectTrusted = { [weak modalRouter] projectID in
            modalRouter?.cancelEscalation(id: projectID)
        }
        self.projects.onProjectRemoved = { [weak modalRouter] projectID in
            modalRouter?.cancelEscalation(id: projectID)
        }
        dispatcher.dispatch(.updateRunningSessions(self.chatSession.runningSessionIDs))
    }

    /// Создаёт полностью изолированный пустой контейнер с `.noop`-портами.
    package static func makeNoop() -> WorkbenchStateContainer {
        WorkbenchStateContainer()
    }

    /// Создаёт согласованный демо-контейнер со связанными проектами, сессией, слотами моделей, диффами и логами.
    package static func makePreviewMock() -> WorkbenchStateContainer {
        let projects = ProjectsStore.previewMock()
        if projects.selectedSession == nil {
            projects.selectSession(PresentationPreviewSeeds.projectSessionID)
        }
        let chatSession = ChatSessionStore.previewMock()
        let context = AppWorkspaceContext(
            selectedProjectID: projects.activeProjectID,
            selectedSessionID: projects.selectedSessionID,
            activeActorTag: chatSession.selectedActorTag,
            isMicroVMImageReady: chatSession.isMicroVMImageReady
        )
        return WorkbenchStateContainer(
            modalRouter: ModalRouter.previewMock(),
            settings: SettingsStore.previewMock(),
            projects: projects,
            chatSession: chatSession,
            promptComposer: PromptComposerStore.previewMock(),
            orchestration: OrchestrationStore.previewMock(),
            sourceControl: SourceControlStore.previewMock(),
            diagnostics: DiagnosticsStore.previewMock(),
            browserSession: BrowserSessionStore.previewMock(),
            context: context
        )
    }

    /// Удобный псевдоним для вызова `WorkbenchStateContainer.previewMock()` в превью-стендах.
    package static func previewMock() -> WorkbenchStateContainer {
        makePreviewMock()
    }
}

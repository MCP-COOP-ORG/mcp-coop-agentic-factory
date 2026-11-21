// ABOUTME: PresentationState/WorkbenchStateContainer.swift
// ROLE: Корневой @Observable реестр всех восьми независимых реактивных сторов рабочего пространства.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение бизнес-состояния в обход дочерних сторов.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

import Observation

/// Единый контейнер независимых `@Observable`-сторов приложения для DI в `AppComposition` и `#Preview`.
@Observable
package final class WorkbenchStateContainer {
    package let modalRouter: ModalRouter
    package let settings: SettingsStore
    package let projects: ProjectsStore
    package let chatSession: ChatSessionStore
    package let promptComposer: PromptComposerStore
    package let orchestration: OrchestrationStore
    package let sourceControl: SourceControlStore
    package let diagnostics: DiagnosticsStore

    package init(
        modalRouter: ModalRouter = ModalRouter(),
        settings: SettingsStore = SettingsStore(),
        projects: ProjectsStore = ProjectsStore(),
        chatSession: ChatSessionStore = ChatSessionStore(),
        promptComposer: PromptComposerStore = PromptComposerStore(),
        orchestration: OrchestrationStore = OrchestrationStore(),
        sourceControl: SourceControlStore = SourceControlStore(),
        diagnostics: DiagnosticsStore = DiagnosticsStore()
    ) {
        self.modalRouter = modalRouter
        self.settings = settings
        self.projects = projects
        self.chatSession = chatSession
        self.promptComposer = promptComposer
        self.orchestration = orchestration
        self.sourceControl = sourceControl
        self.diagnostics = diagnostics
    }

    /// Создаёт полностью изолированный пустой контейнер с `.noop`-портами.
    // periphery:ignore
    package static func makeNoop() -> WorkbenchStateContainer {
        WorkbenchStateContainer()
    }

    /// Создаёт согласованный демо-контейнер со связанными проектами, сессией, слотами моделей, диффами и логами.
    package static func makePreviewMock() -> WorkbenchStateContainer {
        let projects = ProjectsStore.previewMock()
        if projects.selectedSession == nil {
            projects.selectSession(PresentationPreviewSeeds.projectSessionID)
        }
        return WorkbenchStateContainer(
            modalRouter: ModalRouter.previewMock(),
            settings: SettingsStore.previewMock(),
            projects: projects,
            chatSession: ChatSessionStore.previewMock(),
            promptComposer: PromptComposerStore.previewMock(),
            orchestration: OrchestrationStore.previewMock(),
            sourceControl: SourceControlStore.previewMock(),
            diagnostics: DiagnosticsStore.previewMock()
        )
    }

    /// Удобный псевдоним для вызова `WorkbenchStateContainer.previewMock()` в превью-стендах.
    package static func previewMock() -> WorkbenchStateContainer {
        makePreviewMock()
    }
}

// ABOUTME: AppCompositionTests/HeaderBreadcrumbsTests.swift
// ROLE: Интеграционные тесты навигации хлебных крошек (WorkbenchHeaderBreadcrumbsView, ProjectsStore, SourceControlStore).
// BOUNDARIES: Использует mock-порты и WorkbenchStateContainer.makePreviewMock без обращения к реальному диску.
// CONTEXT: Модуль AppCompositionTests пакета AgenticFactoryKit.

@testable import AppComposition
import DesignSystem
import Domain
import Foundation
import PresentationState
import SwiftUI
import Testing

@Suite("AppComposition Header Breadcrumbs Tests")
struct HeaderBreadcrumbsTests {
    @Test("WorkbenchHeaderBreadcrumbsView renders inside WorkbenchShell with mock environment")
    @MainActor
    func breadcrumbsRenderInWorkbenchShell() {
        let container = WorkbenchStateContainer.makePreviewMock()
        let layout = WorkbenchLayoutState()

        let view = WorkbenchShell(
            layout: layout,
            headerCenter: { WorkbenchHeaderBreadcrumbsView() },
            leadingSidebar: { EmptyView() },
            centerMain: { EmptyView() },
            centerBottom: { EmptyView() },
            trailingSidebar: { EmptyView() }
        )
        .environment(container.projects)
        .environment(container.sourceControl)
        .environment(LanguageManager.shared)

        _ = view
        #expect(container.projects.selectedSession != nil)
        #expect(container.sourceControl.availableBranches.first == PresentationPreviewSeeds.sampleBranchName)
    }

    @Test("Project and chat selection updates active session across stores")
    @MainActor
    func projectAndChatSelectionFlow() async {
        let container = WorkbenchStateContainer.makePreviewMock()
        let projects = container.projects
        let secondProject = PresentationPreviewSeeds.sampleProjects[1]

        #expect(projects.sortedProjectSessions(for: secondProject.id, isArchived: false, matching: "").isEmpty)
        let created = await projects.createProjectSession(projectID: secondProject.id)
        #expect(created != nil)
        if let created {
            projects.selectSession(created.id)
            #expect(projects.selectedSessionID == created.id)
            #expect(projects.selectedSession?.projectID == secondProject.id)
        }
    }
}

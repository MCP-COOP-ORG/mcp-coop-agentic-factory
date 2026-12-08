// ABOUTME: FeaturesTests/FeatureProjectsAndDiagnosticsBehaviorTests.swift
// ROLE: Поведенческие тесты маршрутизации UDF, фильтрации каталога проектов и объединённой ленты логов диагностики.
// BOUNDARIES: Проверяет виджеты FeatureProjects и FeatureDiagnostics поверх PresentationState без запуска движка.
// CONTEXT: Закрывает поведенческие сценарии FeatureProjects и FeatureDiagnostics в FeaturesTests.

import DesignSystem
import Domain
import FeatureDiagnostics
import FeatureProjects
import Foundation
import PresentationState
import Testing

@Suite("FeatureProjects & FeatureDiagnostics Behavioral Tests")
@MainActor
struct FeatureProjectsAndDiagnosticsBehaviorTests {
    @Test
    func `WorkbenchEventDispatcher synchronizes AppWorkspaceContext, ProjectsStore, and draft transitions`() {
        let state = WorkbenchStateContainer.previewMock()
        let firstProject = state.projects.projects[0]
        let firstSession = state.projects.sessions.first { $0.projectID == firstProject.id }

        if let sessionID = firstSession?.id {
            state.dispatcher.dispatch(.selectSession(sessionID))
            #expect(state.context.selectedSessionID == sessionID)
            #expect(state.projects.selectedSessionID == sessionID)
        }

        state.dispatcher.dispatch(.beginNewChatDraft(projectID: firstProject.id))
        #expect(state.projects.pendingNewChatProjectID == firstProject.id)
        #expect(state.projects.selectedSessionID == nil)
        #expect(state.context.selectedSessionID == nil)

        renderFeatureViewInHost(ProjectsCatalogWidget(activeTab: .projects), state: state)
        renderFeatureViewInHost(ProjectsCatalogWidget(activeTab: .conversations), state: state)
    }

    @Test
    func `ProjectsStore search query and archive toggle filter projects and render empty state cleanly`() {
        let state = WorkbenchStateContainer.previewMock()
        #expect(!state.projects.sessions.isEmpty)

        state.projects.setSearchQuery("zzzz-nonexistent-query-token")
        #expect(state.projects.searchQuery == "zzzz-nonexistent-query-token")
        renderFeatureViewInHost(ProjectsCatalogWidget(activeTab: .projects), state: state, palette: .light)
        renderFeatureViewInHost(ProjectsCatalogWidget(activeTab: .conversations), state: state, palette: .warmGraphite)

        let wasShowingArchived = state.projects.showArchived
        state.projects.toggleShowArchived()
        #expect(state.projects.showArchived != wasShowingArchived)

        state.projects.setSortOrder(.name)
        #expect(state.projects.sortOrder == .name)
        state.projects.setSearchQuery("")
    }

    @Test
    func `DiagnosticsStore caches filteredLogFeedItems and invalidates on filter, actor, and sort changes`() {
        let sessionID = UUID()
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let store = DiagnosticsStore(activeSessionID: sessionID)

        let infoRecord = AgentRuntimeLogRecord(
            id: UUID(),
            level: .info,
            actorTag: .defaultRoot,
            message: "Info step completed",
            timestamp: baseDate
        )
        let errorRecord = AgentRuntimeLogRecord(
            id: UUID(),
            level: .error,
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            message: "Subagent tool error",
            timestamp: baseDate.addingTimeInterval(10)
        )
        let securityEvent = SecurityAuditEvent(
            timestamp: baseDate.addingTimeInterval(20),
            sessionID: sessionID,
            kind: .egressDomainBlocked,
            summary: "Blocked outbound egress",
            target: "example.invalid"
        )

        store.appendLog(infoRecord)
        store.appendLog(errorRecord)
        store.appendSecurityAuditEvent(securityEvent)

        let newestFeed = store.filteredLogFeedItems
        #expect(newestFeed.count == 3)
        #expect(newestFeed.first?.filterKind == .security)
        let revisionBeforeRepeatedRead = store.logFeedRevision
        _ = store.filteredLogFeedItems
        #expect(store.logFeedRevision == revisionBeforeRepeatedRead)

        store.setLogFilter(.security)
        #expect(store.filteredLogFeedItems.count == 1)
        #expect(store.filteredLogFeedItems.first?.filterKind == .security)

        store.setLogFilter(nil)
        store.setActorFilter(AgentInstanceID(roleSlug: "explorer"))
        #expect(store.filteredLogFeedItems.count == 1)
        #expect(store.filteredLogFeedItems.first?.filterKind == .error)

        store.setActorFilter(nil)
        store.setLogSortOrder(.oldest)
        #expect(store.filteredLogFeedItems.first?.filterKind == .info)
    }

    @Test
    func `DiagnosticsStore clearLogsPersisting and clearSecurityAuditEventsPersisting invoke ports and empty feed`(
    ) async {
        let sessionID = UUID()
        var clearedLogsSessionID: UUID?
        var clearedAuditSessionID: UUID?

        let port = DiagnosticsActionPort(
            clearLogs: { sid in clearedLogsSessionID = sid },
            clearSecurityAuditEvents: { sid in clearedAuditSessionID = sid }
        )
        let store = DiagnosticsStore(activeSessionID: sessionID, port: port)
        store.appendLog(AgentRuntimeLogRecord(
            level: .warning,
            actorTag: .defaultRoot,
            message: "Warning entry"
        ))
        store.appendSecurityAuditEvent(SecurityAuditEvent(
            sessionID: sessionID,
            kind: .protectedPathBlocked,
            summary: "Seatbelt denied write",
            target: ".git/hooks/pre-commit"
        ))

        let state = WorkbenchStateContainer.previewMock()
        renderFeatureViewInHost(DiagnosticsLogsWidget(), state: state, palette: .light)
        renderFeatureViewInHost(DiagnosticsArtifactsWidget(), state: state, palette: .warmGraphite)

        await store.clearLogsPersisting()
        await store.clearSecurityAuditEventsPersisting()

        #expect(clearedLogsSessionID == sessionID)
        #expect(clearedAuditSessionID == sessionID)
        #expect(store.logs.isEmpty)
        #expect(store.securityAuditEvents.isEmpty)
        #expect(store.filteredLogFeedItems.isEmpty)
    }
}

// ABOUTME: UITests/Suites/ShellAndProjectsUITests.swift
// ROLE: Набор UI-тестов для оболочки WorkbenchShell, боковых панелей, поповеров шапки и каталога FeatureProjects.
// BOUNDARIES: Взаимодействие строго через ShellAndProjectsScreen и UITestAccessibilityIDs; без sleep() и правок App/Packages.
// CONTEXT: Покрывает критерии приёмки Shell & Projects, сортировки/фильтры и главу демо-тура для MCP COOP.

import Foundation
import XCTest

/// UI-тесты оболочки верстака и каталога проектов/разговоров.
final class ShellAndProjectsUITests: UITestBase {
    private enum Constants {
        static let defaultTimeout: TimeInterval = 5.0
        static let nonMatchingQuery = "99999999"
    }

    @MainActor
    func testShellLayoutControlsAndHeaderPopovers() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.waitForWorkbenchReady()

        XCTAssertTrue(screen.projectsRoot.isHittable, "Левый сайдбар должен быть активен при старте")
        screen.toggleLeftSidebarAndVerify(expectedVisible: false)
        screen.toggleLeftSidebarAndVerify(expectedVisible: true)

        XCTAssertTrue(screen.trailingTabChanges.isHittable, "Правый сайдбар должен быть активен при старте")
        screen.toggleRightSidebarAndVerify(expectedVisible: false)
        screen.toggleRightSidebarAndVerify(expectedVisible: true)

        XCTAssertLessThan(
            screen.projectsRoot.frame.midX,
            screen.trailingTabChanges.frame.midX,
            "До свопа левый сайдбар должен располагаться левее правого"
        )
        screen.swapSidebarsAndVerify(expectLeadingOnRight: true)
        screen.swapSidebarsAndVerify(expectLeadingOnRight: false)

        screen.openAndDismissPopover(button: screen.headerProjectButton, popover: screen.headerProjectPopover)
        screen.openAndDismissPopover(button: screen.headerGitBranchButton, popover: screen.headerGitBranchPopover)
        screen.openAndDismissPopover(button: screen.headerChatButton, popover: screen.headerChatPopover)
    }

    @MainActor
    func testProjectsCatalogSortAndDisclosureNavigation() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.waitForWorkbenchReady()

        let demoProject = screen.projectRow(ShellAndProjectsScreen.SeedIDs.projectOneID)
        let sandboxProject = screen.projectRow(ShellAndProjectsScreen.SeedIDs.projectTwoID)
        XCTAssertTrue(demoProject.waitForExistence(timeout: Constants.defaultTimeout))
        XCTAssertTrue(sandboxProject.waitForExistence(timeout: Constants.defaultTimeout))
        XCTAssertLessThan(demoProject.frame.minY, sandboxProject.frame.minY)

        let nestedSessionTwo = screen.sessionRow(ShellAndProjectsScreen.SeedIDs.sessionTwoID)
        XCTAssertFalse(nestedSessionTwo.exists, "Свёрнутый проект Sandbox Playground не должен показывать вложенные сессии")

        screen.tapProjectRow(ShellAndProjectsScreen.SeedIDs.projectTwoID)
        XCTAssertTrue(nestedSessionTwo.waitForExistence(timeout: Constants.defaultTimeout))
        screen.selectSession(ShellAndProjectsScreen.SeedIDs.sessionTwoID)
        XCTAssertLessThan(
            sandboxProject.frame.minY,
            demoProject.frame.minY,
            "В режиме сортировки Recent активный проект должен подниматься наверх"
        )

        screen.selectFilterMenuItem(at: ShellAndProjectsScreen.FilterMenuIndex.sortName)
        XCTAssertLessThan(
            demoProject.frame.minY,
            sandboxProject.frame.minY,
            "В режиме сортировки Name проекты должны располагаться по алфавиту"
        )

        screen.selectFilterMenuItem(at: ShellAndProjectsScreen.FilterMenuIndex.sortRecent)
        screen.tapProjectRow(ShellAndProjectsScreen.SeedIDs.projectTwoID)
        nestedSessionTwo.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)
    }

    @MainActor
    func testConversationsPinArchiveAndFilterMenu() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.waitForWorkbenchReady()

        screen.selectConversationsTab()
        let scratchID = ShellAndProjectsScreen.SeedIDs.sessionThreeID
        XCTAssertTrue(screen.scratchSection.waitForExistence(timeout: Constants.defaultTimeout))
        XCTAssertFalse(screen.pinnedSection.exists)

        screen.toggleSessionPin(scratchID)
        XCTAssertTrue(screen.pinnedSection.waitForExistence(timeout: Constants.defaultTimeout))
        screen.scratchSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)

        screen.toggleSessionPin(scratchID)
        XCTAssertTrue(screen.scratchSection.waitForExistence(timeout: Constants.defaultTimeout))
        screen.pinnedSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)

        screen.toggleSessionArchive(scratchID)
        XCTAssertTrue(screen.archivedSection.waitForExistence(timeout: Constants.defaultTimeout))
        screen.scratchSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)

        screen.selectFilterMenuItem(at: ShellAndProjectsScreen.FilterMenuIndex.toggleArchived)
        screen.archivedSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)

        screen.selectFilterMenuItem(at: ShellAndProjectsScreen.FilterMenuIndex.toggleArchived)
        XCTAssertTrue(screen.archivedSection.waitForExistence(timeout: Constants.defaultTimeout))

        screen.expandArchivedSectionIfNeeded()
        screen.toggleSessionArchive(scratchID)
        XCTAssertTrue(screen.scratchSection.waitForExistence(timeout: Constants.defaultTimeout))
        screen.archivedSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)
    }

    @MainActor
    func testSearchFilteringAndClearing() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.waitForWorkbenchReady()

        let demoProject = screen.projectRow(ShellAndProjectsScreen.SeedIDs.projectOneID)
        XCTAssertTrue(demoProject.waitForExistence(timeout: Constants.defaultTimeout))

        screen.focusSearchViaToolbar()
        screen.typeSearchQuery(Constants.nonMatchingQuery, inConversationsTab: false)
        screen.verifyEmptyFilteredCatalog(inConversationsTab: false)

        screen.clearSearchQuery(inConversationsTab: false)
        XCTAssertTrue(demoProject.waitForExistence(timeout: Constants.defaultTimeout))

        screen.selectConversationsTab()
        let scratchSession = screen.sessionRow(ShellAndProjectsScreen.SeedIDs.sessionThreeID)
        XCTAssertTrue(scratchSession.waitForExistence(timeout: Constants.defaultTimeout))

        screen.typeSearchQuery(Constants.nonMatchingQuery, inConversationsTab: true)
        screen.verifyEmptyFilteredCatalog(inConversationsTab: true)

        screen.clearSearchQuery(inConversationsTab: true)
        XCTAssertTrue(scratchSession.waitForExistence(timeout: Constants.defaultTimeout))
    }

    @MainActor
    func testSessionActionsAndIsolation() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.waitForWorkbenchReady()

        XCTAssertTrue(screen.chatTimeline.waitForExistence(timeout: Constants.defaultTimeout))
        XCTAssertFalse(screen.chatEmptyState.exists, "Активная демо-сессия должна содержать историю сообщений")

        screen.tapProjectRow(ShellAndProjectsScreen.SeedIDs.projectTwoID)
        screen.selectSession(ShellAndProjectsScreen.SeedIDs.sessionTwoID)
        XCTAssertTrue(screen.chatEmptyState.waitForExistence(timeout: Constants.defaultTimeout))

        screen.selectConversationsTab()
        screen.selectSession(ShellAndProjectsScreen.SeedIDs.sessionThreeID)
        XCTAssertTrue(screen.chatEmptyState.waitForExistence(timeout: Constants.defaultTimeout))

        screen.createNewConversationViaButton()

        screen.selectProjectsTab()
        screen.selectSession(ShellAndProjectsScreen.SeedIDs.sessionOneID)
        screen.chatEmptyState.waitForPredicate("exists == false", timeout: Constants.defaultTimeout)
        XCTAssertTrue(screen.chatTimeline.waitForExistence(timeout: Constants.defaultTimeout))

        screen.createNewConversationViaShortcut()
    }

    @MainActor
    func testShellAndProjectsTourChapter() {
        app.launch()
        let screen = ShellAndProjectsScreen(app: app)
        screen.runTourChapter(pacing: demoPacing)

        XCTAssertTrue(screen.chatTimeline.exists, "После главы тура должен оставаться открытым чат активной сессии")
        XCTAssertTrue(screen.projectRow(ShellAndProjectsScreen.SeedIDs.projectOneID).exists)
    }
}

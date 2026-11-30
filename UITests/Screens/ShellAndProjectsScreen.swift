// ABOUTME: UITests/Screens/ShellAndProjectsScreen.swift
// ROLE: Screen Object для взаимодействия с каркасом верстака, шапкой, сайдбарами и каталогом проектов/сессий.
// BOUNDARIES: Взаимодействие строго через XCUIApplication и UITestAccessibilityIDs; запрещены sleep() и бизнес-логика.
// CONTEXT: Инкапсулирует переиспользуемые действия и главу демо-тура для Shell и FeatureProjects.

import Foundation
import XCTest

/// Screen Object для оболочки `WorkbenchShell` и каталога `FeatureProjects`.
@MainActor
struct ShellAndProjectsScreen {
    enum SeedIDs {
        static let projectOneID = UUID(uuidString: "A1111111-1111-4111-8111-111111111101") ?? UUID()
        static let projectTwoID = UUID(uuidString: "A1111111-1111-4111-8111-111111111102") ?? UUID()

        static let sessionOneID = UUID(uuidString: "B2222222-2222-4222-8222-222222222201") ?? UUID()
        static let sessionTwoID = UUID(uuidString: "B2222222-2222-4222-8222-222222222202") ?? UUID()
        static let sessionThreeID = UUID(uuidString: "B2222222-2222-4222-8222-222222222203") ?? UUID()
    }

    enum FilterMenuIndex {
        static let sortRecent = 0
        static let sortName = 1
        static let toggleArchived = 2
    }

    private enum Constants {
        static let defaultTimeout: TimeInterval = 5.0
        static let launchTimeout: TimeInterval = 10.0
        static let leadingTabProjects = "projects"
        static let leadingTabConversations = "conversations"
        static let trailingTabChanges = "changes"
        static let nonMatchingQuery = "9999"
        static let deleteKeyCount = 6
    }

    let app: XCUIApplication

    // MARK: - Элементы оболочки

    var workbenchRoot: XCUIElement { app.element(UITestAccessibilityIDs.Shell.workbenchRoot) }
    var toggleLeftSidebarButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.toggleLeftSidebar) }
    var toggleRightSidebarButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.toggleRightSidebar) }
    var swapSidebarsLeadingButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.swapSidebarsLeading) }
    var swapSidebarsTrailingButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.swapSidebarsTrailing) }
    var shellSearchButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.search) }
    var headerProjectButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerProjectButton) }
    var headerGitBranchButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerGitBranchButton) }
    var headerChatButton: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerChatButton) }
    var headerProjectPopover: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerProjectPopover) }
    var headerGitBranchPopover: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerGitBranchPopover) }
    var headerChatPopover: XCUIElement { app.element(UITestAccessibilityIDs.Shell.headerChatPopover) }

    // MARK: - Элементы каталога и чата

    var projectsRoot: XCUIElement { app.element(UITestAccessibilityIDs.Projects.root) }
    var projectsSearchField: XCUIElement { app.textFields[UITestAccessibilityIDs.Projects.projectsSearchField].firstMatch }
    var conversationsSearchField: XCUIElement { app.textFields[UITestAccessibilityIDs.Projects.conversationsSearchField].firstMatch }
    var newConversationButton: XCUIElement { app.element(UITestAccessibilityIDs.Projects.newConversationButton) }
    var filterMenuButton: XCUIElement { app.element(UITestAccessibilityIDs.Projects.filterMenuButton) }
    var projectsEmptyState: XCUIElement { app.element(UITestAccessibilityIDs.Projects.emptyState) }
    var pinnedSection: XCUIElement { app.element(UITestAccessibilityIDs.Projects.pinnedSection) }
    var scratchSection: XCUIElement { app.element(UITestAccessibilityIDs.Projects.scratchSection) }
    var archivedSection: XCUIElement { app.element(UITestAccessibilityIDs.Projects.archivedSection) }
    var leadingTabProjects: XCUIElement { app.element(UITestAccessibilityIDs.Shell.leadingSidebarTab(Constants.leadingTabProjects)) }
    var leadingTabConversations: XCUIElement { app.element(UITestAccessibilityIDs.Shell.leadingSidebarTab(Constants.leadingTabConversations)) }
    var trailingTabChanges: XCUIElement { app.element(UITestAccessibilityIDs.Shell.trailingSidebarTab(Constants.trailingTabChanges)) }
    var chatTimeline: XCUIElement { app.element(UITestAccessibilityIDs.Chat.timeline) }
    var chatEmptyState: XCUIElement { app.element(UITestAccessibilityIDs.Chat.emptyState) }

    func projectRow(_ projectID: UUID) -> XCUIElement {
        app.element(UITestAccessibilityIDs.Projects.projectRow(projectID))
    }

    func sessionRow(_ sessionID: UUID) -> XCUIElement {
        app.element(UITestAccessibilityIDs.Projects.sessionRow(sessionID))
    }

    func sessionPinButton(_ sessionID: UUID) -> XCUIElement {
        app.element(UITestAccessibilityIDs.scopedID("projects", "sessionPinButton", item: sessionID.uuidString))
    }

    func sessionArchiveButton(_ sessionID: UUID) -> XCUIElement {
        app.element(UITestAccessibilityIDs.scopedID("projects", "sessionArchiveButton", item: sessionID.uuidString))
    }

    // MARK: - Базовые действия оболочки

    func waitForWorkbenchReady(file: StaticString = #file, line: UInt = #line) {
        let ready = workbenchRoot.waitForExistence(timeout: Constants.launchTimeout)
        XCTAssertTrue(ready, "Рабочее пространство должно отрендериться после запуска", file: file, line: line)
        let rootVisible = projectsRoot.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(rootVisible, "Левый сайдбар каталога проектов должен отображаться", file: file, line: line)
    }

    func toggleLeftSidebarAndVerify(expectedVisible: Bool, file: StaticString = #file, line: UInt = #line) {
        toggleLeftSidebarButton.waitAndTap(file: file, line: line)
        projectsRoot.waitForPredicate(
            "isHittable == %@",
            args: [NSNumber(value: expectedVisible)],
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )
        waitForCondition(timeout: Constants.defaultTimeout, description: "Ширина левого сайдбара", file: file, line: line) {
            expectedVisible ? projectsRoot.frame.width > 10 : projectsRoot.frame.width <= 1
        }
    }

    func toggleRightSidebarAndVerify(expectedVisible: Bool, file: StaticString = #file, line: UInt = #line) {
        toggleRightSidebarButton.waitAndTap(file: file, line: line)
        trailingTabChanges.waitForPredicate(
            "isHittable == %@",
            args: [NSNumber(value: expectedVisible)],
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )
    }

    func swapSidebarsAndVerify(expectLeadingOnRight: Bool, file: StaticString = #file, line: UInt = #line) {
        let button = expectLeadingOnRight ? swapSidebarsLeadingButton : swapSidebarsTrailingButton
        button.waitAndTap(file: file, line: line)
        waitForCondition(timeout: Constants.defaultTimeout, description: "Своп боковых панелей", file: file, line: line) {
            expectLeadingOnRight
                ? projectsRoot.frame.midX > trailingTabChanges.frame.midX
                : projectsRoot.frame.midX < trailingTabChanges.frame.midX
        }
    }

    func openAndDismissPopover(
        button: XCUIElement,
        popover: XCUIElement,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        XCTAssertFalse(popover.exists, "Поповер не должен быть открыт до нажатия", file: file, line: line)
        button.waitAndTap(file: file, line: line)
        let opened = popover.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(opened, "Поповер должен открыться после нажатия на кнопку", file: file, line: line)
        app.typeKey(.escape, modifierFlags: [])
        popover.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
    }

    // MARK: - Навигация и действия каталога

    func selectProjectsTab(file: StaticString = #file, line: UInt = #line) {
        leadingTabProjects.waitAndTap(file: file, line: line)
        let fieldExists = projectsSearchField.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(fieldExists, "Поле поиска проектов должно отобразиться на вкладке Projects", file: file, line: line)
    }

    func selectConversationsTab(file: StaticString = #file, line: UInt = #line) {
        leadingTabConversations.waitAndTap(file: file, line: line)
        let fieldExists = conversationsSearchField.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(fieldExists, "Поле поиска разговоров должно отобразиться на вкладке Conversations", file: file, line: line)
    }

    func tapProjectRow(_ projectID: UUID, file: StaticString = #file, line: UInt = #line) {
        let row = projectRow(projectID)
        XCTAssertTrue(row.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
        let disclosureButton = row.buttons.firstMatch
        if disclosureButton.exists {
            disclosureButton.waitAndTap(file: file, line: line)
        } else {
            row.waitAndTap(file: file, line: line)
        }
    }

    func selectSession(_ sessionID: UUID, file: StaticString = #file, line: UInt = #line) {
        let row = sessionRow(sessionID)
        XCTAssertTrue(row.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
        let button = row.buttons.firstMatch
        if button.exists {
            button.waitAndTap(file: file, line: line)
        } else {
            row.waitAndTap(file: file, line: line)
        }
    }

    func toggleSessionPin(_ sessionID: UUID, file: StaticString = #file, line: UInt = #line) {
        triggerSessionContextMenuAction(
            sessionID: sessionID,
            primaryTitle: "Pin",
            alternateTitle: "Unpin",
            file: file,
            line: line
        )
    }

    func toggleSessionArchive(_ sessionID: UUID, file: StaticString = #file, line: UInt = #line) {
        triggerSessionContextMenuAction(
            sessionID: sessionID,
            primaryTitle: "Archive",
            alternateTitle: "Unarchive",
            file: file,
            line: line
        )
    }

    private func triggerSessionContextMenuAction(
        sessionID: UUID,
        primaryTitle: String,
        alternateTitle: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let row = sessionRow(sessionID)
        XCTAssertTrue(row.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
        selectSession(sessionID, file: file, line: line)
        row.rightClick()

        let primaryItem = app.menuItems[primaryTitle].firstMatch
        let alternateItem = app.menuItems[alternateTitle].firstMatch
        if primaryItem.waitForExistence(timeout: 2.0) {
            primaryItem.click()
            return
        }
        if alternateItem.exists {
            alternateItem.click()
            return
        }

        app.menuBars.menuBarItems["Edit"].firstMatch.click()
        if primaryItem.waitForExistence(timeout: 2.0) {
            primaryItem.click()
        } else {
            alternateItem.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        }
    }

    func expandArchivedSectionIfNeeded(file: StaticString = #file, line: UInt = #line) {
        XCTAssertTrue(archivedSection.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
        if !sessionRow(SeedIDs.sessionThreeID).exists {
            archivedSection.buttons.firstMatch.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        }
    }

    func selectFilterMenuItem(at index: Int, file: StaticString = #file, line: UInt = #line) {
        filterMenuButton.waitAndTap(file: file, line: line)
        let buttonMenuItem = filterMenuButton.menuItems.element(boundBy: index)
        if buttonMenuItem.waitForExistence(timeout: Constants.defaultTimeout) {
            buttonMenuItem.click()
            return
        }
        let appMenuItem = app.menus.firstMatch.menuItems.element(boundBy: index)
        appMenuItem.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
    }

    func focusSearchViaToolbar(file: StaticString = #file, line: UInt = #line) {
        shellSearchButton.waitAndTap(file: file, line: line)
    }

    func typeSearchQuery(_ query: String, inConversationsTab: Bool, file: StaticString = #file, line: UInt = #line) {
        app.activate()
        let field = resolvedSearchField(inConversationsTab: inConversationsTab, file: file, line: line)
        clickElementViaWindowOffset(field)
        app.typeText(query)
        if (field.value as? String)?.isEmpty ?? true {
            shellSearchButton.waitAndTap(file: file, line: line)
            app.typeText(query)
        }
    }

    func clearSearchQuery(inConversationsTab: Bool, file: StaticString = #file, line: UInt = #line) {
        app.activate()
        let field = resolvedSearchField(inConversationsTab: inConversationsTab, file: file, line: line)
        let currentLength = (field.value as? String)?.count ?? Constants.deleteKeyCount
        let deleteCount = max(Constants.deleteKeyCount, currentLength + 1)
        let deleteSequence = String(repeating: XCUIKeyboardKey.delete.rawValue, count: deleteCount)
        clickElementViaWindowOffset(field)
        app.typeText(deleteSequence)
    }

    private func clickElementViaWindowOffset(_ element: XCUIElement) {
        let window = app.windows.firstMatch
        let windowFrame = window.frame
        let elementFrame = element.frame
        let offset = CGVector(
            dx: elementFrame.midX - windowFrame.minX,
            dy: elementFrame.midY - windowFrame.minY
        )
        window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(offset)
            .click()
    }

    private func resolvedSearchField(
        inConversationsTab: Bool,
        file: StaticString = #file,
        line: UInt = #line
    ) -> XCUIElement {
        let id = inConversationsTab
            ? UITestAccessibilityIDs.Projects.conversationsSearchField
            : UITestAccessibilityIDs.Projects.projectsSearchField
        waitForCondition(timeout: Constants.defaultTimeout, description: "Доступное поле поиска \(id)", file: file, line: line) {
            findHittableTextField(in: app.textFields.matching(identifier: id)) != nil
                || findHittableTextField(in: projectsRoot.textFields) != nil
        }
        return findHittableTextField(in: app.textFields.matching(identifier: id))
            ?? findHittableTextField(in: projectsRoot.textFields)
            ?? projectsRoot.textFields.firstMatch
    }

    private func findHittableTextField(in query: XCUIElementQuery) -> XCUIElement? {
        query.allElementsBoundByIndex.first { element in
            element.exists
                && element.isHittable
                && element.frame.minX.isFinite
                && element.frame.minY.isFinite
                && element.frame.width > 10
        }
    }

    func verifyEmptyFilteredCatalog(inConversationsTab: Bool, file: StaticString = #file, line: UInt = #line) {
        if inConversationsTab {
            sessionRow(SeedIDs.sessionThreeID).waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
            scratchSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
            pinnedSection.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        } else {
            projectRow(SeedIDs.projectOneID).waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
            projectRow(SeedIDs.projectTwoID).waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        }
    }

    func createNewConversationViaButton(file: StaticString = #file, line: UInt = #line) {
        selectConversationsTab(file: file, line: line)
        newConversationButton.waitAndTap(file: file, line: line)
        let emptyShown = chatEmptyState.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(emptyShown, "Новый черновик разговора должен отобразить пустой таймлайн чата", file: file, line: line)
    }

    func createNewConversationViaShortcut(file: StaticString = #file, line: UInt = #line) {
        app.typeKey("n", modifierFlags: .command)
        let emptyShown = chatEmptyState.waitForExistence(timeout: Constants.defaultTimeout)
        XCTAssertTrue(emptyShown, "Горячая клавиша Cmd+N должна создать новый черновик разговора", file: file, line: line)
    }

    // MARK: - Глава демо-тура

    /// Выполняет плавный EN-обход оболочки и каталога проектов, оставляя активным AgenticFactory Demo для главы чата.
    func runTourChapter(pacing: TimeInterval, file: StaticString = #file, line: UInt = #line) {
        XCTContext.runActivity(named: "Shell & Projects: Verify seeded workspace & layout toggles") { _ in
            waitForWorkbenchReady(file: file, line: line)
            XCTAssertTrue(projectRow(SeedIDs.projectOneID).waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
            XCTAssertTrue(projectRow(SeedIDs.projectTwoID).waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
            app.demoPause(pacing)
            toggleRightSidebarAndVerify(expectedVisible: false, file: file, line: line)
            app.demoPause(pacing)
            toggleRightSidebarAndVerify(expectedVisible: true, file: file, line: line)
        }

        XCTContext.runActivity(named: "Shell & Projects: Inspect header popovers") { _ in
            openAndDismissPopover(button: headerProjectButton, popover: headerProjectPopover, file: file, line: line)
            openAndDismissPopover(button: headerGitBranchButton, popover: headerGitBranchPopover, file: file, line: line)
            openAndDismissPopover(button: headerChatButton, popover: headerChatPopover, file: file, line: line)
        }

        XCTContext.runActivity(named: "Shell & Projects: Conversations, pin/unpin, search & restore") { _ in
            selectConversationsTab(file: file, line: line)
            XCTAssertTrue(sessionRow(SeedIDs.sessionThreeID).waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
            toggleSessionPin(SeedIDs.sessionThreeID, file: file, line: line)
            XCTAssertTrue(pinnedSection.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
            app.demoPause(pacing)
            toggleSessionPin(SeedIDs.sessionThreeID, file: file, line: line)
            XCTAssertTrue(scratchSection.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)

            typeSearchQuery(Constants.nonMatchingQuery, inConversationsTab: true, file: file, line: line)
            verifyEmptyFilteredCatalog(inConversationsTab: true, file: file, line: line)
            app.demoPause(pacing)
            clearSearchQuery(inConversationsTab: true, file: file, line: line)
            XCTAssertTrue(sessionRow(SeedIDs.sessionThreeID).waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
        }

        XCTContext.runActivity(named: "Shell & Projects: Leave AgenticFactory Demo active for Chat") { _ in
            selectProjectsTab(file: file, line: line)
            if !sessionRow(SeedIDs.sessionOneID).exists {
                tapProjectRow(SeedIDs.projectOneID, file: file, line: line)
            }
            selectSession(SeedIDs.sessionOneID, file: file, line: line)
            XCTAssertTrue(chatTimeline.waitForExistence(timeout: Constants.defaultTimeout), file: file, line: line)
            app.demoPause(pacing)
        }
    }

    // MARK: - Внутренние хелперы ожидания

    private func waitForCondition(
        timeout: TimeInterval,
        description: String,
        file: StaticString = #file,
        line: UInt = #line,
        condition: @escaping @MainActor @Sendable () -> Bool
    ) {
        let predicate = NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "Условие '\(description)' не выполнилось за \(timeout)с", file: file, line: line)
    }
}

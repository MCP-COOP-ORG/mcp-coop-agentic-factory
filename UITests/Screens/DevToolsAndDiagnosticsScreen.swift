// ABOUTME: UITests/Screens/DevToolsAndDiagnosticsScreen.swift
// ROLE: Screen Object для взаимодействия с терминалом, контролем версий, диффами, логами, артефактами и аудитом безопасности.
// BOUNDARIES: Взаимодействие строго через XCUIApplication, UITestAccessibilityIDs и предикаты ожидания; без sleep().
// CONTEXT: Инкапсулирует переиспользуемые действия и главу демонстрационного тура для модуля DevTools & Diagnostics.

import Foundation
import XCTest

/// Экранный объект для тестирования и демонстрации терминала, Source Control, DiffViewer и диагностики.
@MainActor
struct DevToolsAndDiagnosticsScreen {
    private enum Metrics {
        static let defaultTimeout: TimeInterval = 5.0
    }

    private enum TabSlug {
        static let terminal = "terminal"
        static let prompt = "prompt"
        static let changes = "changes"
        static let artifacts = "artifacts"
        static let logs = "logs"
    }

    private enum Scope {
        static let sourceControl = "sourceControl"
        static let diagnostics = "diagnostics"
    }

    private enum ModalTokens {
        static let closeButtonIdentifier = "xmark"
        static let notExistsPredicate = "exists == false"
        static let notHittablePredicate = "isHittable == false"
        static let hittablePredicate = "isHittable == true"
    }

    let app: XCUIApplication

    init(app: XCUIApplication) {
        self.app = app
    }

    // MARK: - Terminal & Bottom Dock

    var promptEditor: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.textEditor)
    }

    var terminalStatusBar: XCUIElement {
        app.element(UITestAccessibilityIDs.Terminal.statusBar)
    }

    var terminalWorkingDirectoryBadge: XCUIElement {
        app.element(UITestAccessibilityIDs.Terminal.workingDirectoryBadge)
    }

    var terminalClearButton: XCUIElement {
        app.element(UITestAccessibilityIDs.Terminal.clearButton)
    }

    var terminalRestartButton: XCUIElement {
        app.element(UITestAccessibilityIDs.Terminal.restartButton)
    }

    func switchBottomDockToTerminal(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.Shell.centerBottomTab(TabSlug.terminal))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(
            terminalStatusBar.waitForExistence(timeout: Metrics.defaultTimeout),
            "Панель управления терминалом (statusBar) должна отобразиться",
            file: file,
            line: line
        )
        XCTAssertTrue(terminalWorkingDirectoryBadge.exists, "Бейдж рабочей директории должен отображаться", file: file, line: line)
        XCTAssertTrue(terminalClearButton.exists, "Кнопка очистки буфера должна отображаться", file: file, line: line)
        XCTAssertTrue(terminalRestartButton.exists, "Кнопка перезапуска оболочки должна отображаться", file: file, line: line)
        promptEditor.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    func switchBottomDockToPrompt(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.Shell.centerBottomTab(TabSlug.prompt))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(
            promptEditor.waitForExistence(timeout: Metrics.defaultTimeout),
            "Редактор промпта должен вернуться после переключения нижней панели",
            file: file,
            line: line
        )
        terminalStatusBar.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    // MARK: - Source Control & DiffViewer

    var changesRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.SourceControl.changesRoot)
    }

    var diffViewerModal: XCUIElement {
        app.element(UITestAccessibilityIDs.SourceControl.diffViewerModal)
    }

    var diffViewerTextView: XCUIElement {
        app.element(UITestAccessibilityIDs.SourceControl.diffViewerTextView)
    }

    func changedFileRow(path: String) -> XCUIElement {
        app.element(UITestAccessibilityIDs.SourceControl.fileRow(path))
    }

    func selectChangesTab(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.Shell.trailingSidebarTab(TabSlug.changes))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(
            changesRoot.waitForExistence(timeout: Metrics.defaultTimeout),
            "Корневой контейнер вкладки Changes должен отобразиться",
            file: file,
            line: line
        )
    }

    func exerciseChangesFiltersAndSort(
        seededFilePath: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let seededRow = changedFileRow(path: seededFilePath)
        XCTAssertTrue(seededRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        for kind in ["added", "deleted"] {
            app.element(UITestAccessibilityIDs.scopedID(Scope.sourceControl, "filterKind", item: kind))
                .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
            seededRow.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
        }

        app.element(UITestAccessibilityIDs.scopedID(Scope.sourceControl, "filterKind", item: "modified"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(seededRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        app.element(UITestAccessibilityIDs.scopedID(Scope.sourceControl, "filterAll"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(seededRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        cycleSortMenu(
            menuButtonID: UITestAccessibilityIDs.scopedID(Scope.sourceControl, "filterMenuButton"),
            firstOptionIndex: 1,
            restoreOptionIndex: 0,
            file: file,
            line: line
        )

        app.element(UITestAccessibilityIDs.SourceControl.refreshButton)
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(seededRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func openDiffViewer(forFilePath path: String, file: StaticString = #file, line: UInt = #line) {
        let row = changedFileRow(path: path)
        XCTAssertTrue(row.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        XCTAssertFalse(diffViewerModal.exists, "DiffViewer не должен быть открыт до выбора файла", file: file, line: line)

        let rowButton = row.buttons.firstMatch
        if rowButton.exists {
            rowButton.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        } else {
            row.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        }

        XCTAssertTrue(diffViewerModal.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        XCTAssertTrue(diffViewerTextView.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func selectFileInsideDiffViewer(path: String, file: StaticString = #file, line: UInt = #line) {
        let modalRow = app.element(UITestAccessibilityIDs.scopedID(Scope.sourceControl, "diffViewerFile", item: path))
        XCTAssertTrue(modalRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        let rowButton = modalRow.buttons.firstMatch
        if rowButton.exists {
            rowButton.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        } else {
            modalRow.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        }
        XCTAssertTrue(diffViewerTextView.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func closeDiffViewer(file: StaticString = #file, line: UInt = #line) {
        diffViewerModal.buttons[ModalTokens.closeButtonIdentifier].firstMatch
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        diffViewerModal.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    // MARK: - Diagnostics: Artifacts, Logs & Security Audit

    var logsRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.Diagnostics.logsRoot)
    }

    var artifactsRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.Diagnostics.artifactsRoot)
    }

    var sandboxContourBadge: XCUIElement {
        app.element(UITestAccessibilityIDs.Shell.headerSandboxContourBadge)
    }

    var firstActivityLogEntry: XCUIElement {
        let prefix = UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.entry") + "."
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
    }

    var firstSecurityAuditRow: XCUIElement {
        let prefix = UITestAccessibilityIDs.scopedID(Scope.diagnostics, "securityAudit.event") + "."
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
    }

    func artifactRow(fileName: String) -> XCUIElement {
        app.element(UITestAccessibilityIDs.Diagnostics.artifactsItemRow(fileName))
    }

    func selectArtifactsTab(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.Shell.trailingSidebarTab(TabSlug.artifacts))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(artifactsRoot.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func exerciseArtifactsFiltersSortAndGroupToggle(
        seededFileName: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let itemRow = artifactRow(fileName: seededFileName)
        XCTAssertTrue(itemRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        for kind in ["walkthrough", "image", "attachment"] {
            app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "artifacts.kind", item: kind))
                .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
            itemRow.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
        }

        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "artifacts.kind", item: "plan"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(itemRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "artifacts.kind.all"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(itemRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        cycleSortMenu(
            menuButtonID: UITestAccessibilityIDs.scopedID(Scope.diagnostics, "artifacts.filterMenuButton"),
            firstOptionIndex: 1,
            restoreOptionIndex: 0,
            file: file,
            line: line
        )

        let groupRow = app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "artifacts.group", item: "plan"))
        groupRow.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        itemRow.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
        groupRow.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(itemRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func selectLogsTab(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.Shell.trailingSidebarTab(TabSlug.logs))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(logsRoot.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func exerciseAllLogFiltersAndSort(file: StaticString = #file, line: UInt = #line) {
        XCTAssertTrue(firstActivityLogEntry.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        XCTAssertTrue(firstSecurityAuditRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        for emptyLevel in ["success", "warning", "error"] {
            app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.level", item: emptyLevel))
                .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
            firstActivityLogEntry.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
        }

        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.level", item: "info"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(firstActivityLogEntry.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        firstSecurityAuditRow.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)

        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.level", item: "security"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(firstSecurityAuditRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        firstActivityLogEntry.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)

        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.level.all"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(firstActivityLogEntry.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        XCTAssertTrue(firstSecurityAuditRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)

        cycleSortMenuByID(
            menuButtonID: UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.actorMenuButton"),
            firstItemID: UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.sort", item: "oldest"),
            restoreItemID: UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.sort", item: "newest"),
            file: file,
            line: line
        )
    }

    func openClearLogsPopoverAndCancel(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.clearButton"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        let popover = app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.clearConfirmPopover"))
        XCTAssertTrue(popover.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        let cancelButton = app.popovers.firstMatch.buttons["Cancel"].firstMatch
        if cancelButton.exists {
            cancelButton.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        } else {
            app.typeKey(.escape, modifierFlags: [])
        }
        popover.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
        XCTAssertTrue(firstActivityLogEntry.exists, "Отмена очистки должна сохранить записи логов", file: file, line: line)
    }

    func clearLogsWithConfirmation(file: StaticString = #file, line: UInt = #line) {
        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.clearButton"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        let popover = app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.clearConfirmPopover"))
        XCTAssertTrue(popover.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
        app.element(UITestAccessibilityIDs.scopedID(Scope.diagnostics, "logs.clearConfirmButton"))
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        firstActivityLogEntry.waitForPredicate(ModalTokens.notExistsPredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    func openSecurityAuditViaHeaderBadge(file: StaticString = #file, line: UInt = #line) {
        sandboxContourBadge.waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        selectLogsTab(file: file, line: line)
        XCTAssertTrue(firstSecurityAuditRow.waitForExistence(timeout: Metrics.defaultTimeout), file: file, line: line)
    }

    func verifyRightSidebarCollapsed(file: StaticString = #file, line: UInt = #line) {
        artifactsRoot.waitForPredicate(ModalTokens.notHittablePredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    func verifyRightSidebarExpanded(file: StaticString = #file, line: UInt = #line) {
        artifactsRoot.waitForPredicate(ModalTokens.hittablePredicate, timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    // MARK: - Private Menu Helpers

    private func cycleSortMenu(
        menuButtonID: String,
        firstOptionIndex: Int,
        restoreOptionIndex: Int,
        file: StaticString,
        line: UInt
    ) {
        let windowMenuItems = app.windows.firstMatch.menuItems
        app.element(menuButtonID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        windowMenuItems.element(boundBy: firstOptionIndex)
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        app.element(menuButtonID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        windowMenuItems.element(boundBy: restoreOptionIndex)
            .waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    private func cycleSortMenuByID(
        menuButtonID: String,
        firstItemID: String,
        restoreItemID: String,
        file: StaticString,
        line: UInt
    ) {
        app.element(menuButtonID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        app.element(firstItemID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        app.element(menuButtonID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
        app.element(restoreItemID).waitAndTap(timeout: Metrics.defaultTimeout, file: file, line: line)
    }

    // MARK: - Tour Chapter

    /// Выполняет плавный демонстрационный проход по терминалу, Source Control, артефактам, логам и аудиту безопасности.
    func runTourChapter(pacing: TimeInterval) {
        XCTContext.runActivity(named: "DevTools & Diagnostics Walkthrough") { _ in
            switchBottomDockToTerminal()
            app.demoPause(pacing)

            switchBottomDockToPrompt()
            app.demoPause(pacing)

            selectChangesTab()
            exerciseChangesFiltersAndSort(seededFilePath: "Package.swift")
            app.demoPause(pacing)

            openDiffViewer(forFilePath: "Package.swift")
            app.demoPause(pacing)
            selectFileInsideDiffViewer(path: "README.md")
            app.demoPause(pacing)
            closeDiffViewer()
            app.demoPause(pacing)

            selectArtifactsTab()
            exerciseArtifactsFiltersSortAndGroupToggle(seededFileName: "plan.md")
            app.demoPause(pacing)

            openSecurityAuditViaHeaderBadge()
            app.demoPause(pacing)

            exerciseAllLogFiltersAndSort()
            openClearLogsPopoverAndCancel()
            app.demoPause(pacing)
        }
    }
}

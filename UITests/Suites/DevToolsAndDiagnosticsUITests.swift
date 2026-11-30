// ABOUTME: UITests/Suites/DevToolsAndDiagnosticsUITests.swift
// ROLE: UI-тесты для терминала, Source Control (DiffViewer), диагностических логов, артефактов и аудита безопасности.
// BOUNDARIES: Строго XCUIApplication + UITestAccessibilityIDs + DevToolsAndDiagnosticsScreen; без sleep() и без правок кода приложения.
// CONTEXT: Покрывает переключения нижней панели, фильтры и сортировки правого сайдбара, диффы Git, логи, артефакты и аудит безопасности.

import Foundation
import XCTest

/// Набор UI-тестов для терминала, Source Control и диагностических вкладок MCP COOP.
final class DevToolsAndDiagnosticsUITests: UITestBase {
    private enum Metrics {
        static let launchTimeout: TimeInterval = 10.0
        static let defaultTimeout: TimeInterval = 5.0
    }

    private enum SeedFiles {
        static let packageManifest = "Package.swift"
        static let readme = "README.md"
        static let planArtifact = "plan.md"
    }

    @MainActor
    private func launchWorkbench() -> DevToolsAndDiagnosticsScreen {
        app.launch()
        let workbenchRoot = app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
        XCTAssertTrue(
            workbenchRoot.waitForExistence(timeout: Metrics.launchTimeout),
            "Главное рабочее пространство (workbenchRoot) должно отрендериться после запуска"
        )
        return DevToolsAndDiagnosticsScreen(app: app)
    }

    @MainActor
    func testBottomDockTerminalAndPromptSwitching() {
        let screen = launchWorkbench()

        XCTAssertTrue(
            screen.promptEditor.waitForExistence(timeout: Metrics.defaultTimeout),
            "Редактор промпта должен быть активен по умолчанию в нижней панели"
        )
        XCTAssertFalse(
            screen.terminalStatusBar.exists,
            "Панель управления терминалом не должна отображаться до переключения вкладки"
        )

        screen.switchBottomDockToTerminal()
        screen.switchBottomDockToPrompt()
    }

    @MainActor
    func testSourceControlFiltersSortAndDiffViewer() {
        let screen = launchWorkbench()

        screen.selectChangesTab()
        XCTAssertTrue(
            screen.changedFileRow(path: SeedFiles.packageManifest).waitForExistence(timeout: Metrics.defaultTimeout),
            "Сидированное изменение Package.swift должно отображаться в списке Changes"
        )
        XCTAssertTrue(
            screen.changedFileRow(path: SeedFiles.readme).waitForExistence(timeout: Metrics.defaultTimeout),
            "Сидированное изменение README.md должно отображаться в списке Changes"
        )

        screen.exerciseChangesFiltersAndSort(seededFilePath: SeedFiles.packageManifest)
        screen.openDiffViewer(forFilePath: SeedFiles.packageManifest)
        screen.selectFileInsideDiffViewer(path: SeedFiles.readme)
        screen.closeDiffViewer()
    }

    @MainActor
    func testDiagnosticsLogsFiltersSortAndClear() {
        let screen = launchWorkbench()

        screen.selectLogsTab()
        screen.exerciseAllLogFiltersAndSort()
        screen.openClearLogsPopoverAndCancel()
        screen.clearLogsWithConfirmation()
    }

    @MainActor
    func testDiagnosticsArtifactsAndHeaderSecurityAuditBadge() {
        let screen = launchWorkbench()

        screen.selectArtifactsTab()
        screen.exerciseArtifactsFiltersSortAndGroupToggle(seededFileName: SeedFiles.planArtifact)

        // Скрываем правую панель (ширина 0 + allowsHitTesting(false)) и проверяем открытие через sandboxContourBadge
        app.element(UITestAccessibilityIDs.Shell.toggleRightSidebar)
            .waitAndTap(timeout: Metrics.defaultTimeout)
        screen.verifyRightSidebarCollapsed()

        screen.sandboxContourBadge.waitAndTap(timeout: Metrics.defaultTimeout)
        screen.verifyRightSidebarExpanded()
        screen.selectLogsTab()
        XCTAssertTrue(
            screen.firstSecurityAuditRow.waitForExistence(timeout: Metrics.defaultTimeout),
            "Событие аудита безопасности должно отображаться во вкладке Logs"
        )
    }

    @MainActor
    func testDevToolsAndDiagnosticsTourChapter() {
        let screen = launchWorkbench()
        screen.runTourChapter(pacing: demoPacing)
    }
}

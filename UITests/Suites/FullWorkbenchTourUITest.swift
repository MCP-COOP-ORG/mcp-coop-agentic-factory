// ABOUTME: UITests/Suites/FullWorkbenchTourUITest.swift
// ROLE: Сквозной демонстрационный UI-тур всего рабочего пространства MCP COOP в одном окне без перезапусков.
// BOUNDARIES: Единственный запуск XCUIApplication; строго EN-локаль, Screen Objects, XCTContext.runActivity и zero-sleep.
// CONTEXT: Объединяет все 5 функциональных глав тура для регрессии и записи единого видео-тура.

import Foundation
import XCTest

/// Сквозной EN-тур по всем 5 функциональным контурам MCP COOP в одном окне без перезапусков.
final class FullWorkbenchTourUITest: UITestBase {
    private enum Metrics {
        static let launchTimeout: TimeInterval = 10.0
        static let defaultTimeout: TimeInterval = 5.0
    }

    @MainActor
    func testFullWorkbenchInteractiveTour() {
        launchAndPrepareWindow(timeout: Metrics.launchTimeout)

        let workbenchRoot = app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
        XCTAssertTrue(
            workbenchRoot.waitForExistence(timeout: Metrics.launchTimeout),
            "Главное рабочее пространство (workbenchRoot) должно отрендериться при старте тура"
        )

        let pacing = demoPacing
        app.demoPause(pacing)

        XCTContext.runActivity(named: "Chapter 1: Shell Layout & Projects Catalog") { _ in
            ShellAndProjectsScreen(app: app).runTourChapter(pacing: pacing)
        }

        XCTContext.runActivity(named: "Chapter 2: Chat Timeline, @mention, /plan, /grill-me & Composer") { _ in
            ChatAndComposerScreen(app: app).runTourChapter(pacing: pacing)
        }

        XCTContext.runActivity(named: "Chapter 3: Orchestration — Pipeline, Harness, Context Graph & Telemetry") { _ in
            OrchestrationDeckScreen(app: app).runTourChapter(pacing: pacing)
        }

        XCTContext.runActivity(named: "Chapter 4: DevTools — Terminal, Source Control DiffViewer, Artifacts & Logs") { _ in
            DevToolsAndDiagnosticsScreen(app: app).runTourChapter(pacing: pacing)
        }

        XCTContext.runActivity(named: "Chapter 5: Zero-Trust Modals & Settings (6 Sections)") { _ in
            SettingsAndModalsScreen(app: app).runTourChapter(pacing: pacing)
        }

        XCTContext.runActivity(named: "Final Verification: Clean Single-Window State") { _ in
            XCTAssertTrue(workbenchRoot.exists, "Рабочее пространство должно оставаться активным в конце тура")
            app.element(UITestAccessibilityIDs.Settings.modal)
                .waitForPredicate("exists == false", timeout: Metrics.defaultTimeout)
            app.element(UITestAccessibilityIDs.Modal.escalationContainer)
                .waitForPredicate("exists == false", timeout: Metrics.defaultTimeout)
        }
    }
}

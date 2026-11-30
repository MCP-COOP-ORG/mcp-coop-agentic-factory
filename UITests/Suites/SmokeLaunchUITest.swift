// ABOUTME: UITests/Suites/SmokeLaunchUITest.swift
// ROLE: Дымовой тест холодного старта приложения, проверяющий сидированный профиль и базовые переходы состояния.
// BOUNDARIES: Взаимодействие строго через XCUIApplication и селекторы UITestAccessibilityIDs.
// CONTEXT: Базовый дымовой тест холодного старта рабочего пространства MCP COOP.

import Foundation
import XCTest

/// Дымовой тест холодного старта приложения с сидированием демо-данных.
final class SmokeLaunchUITest: UITestBase {
    private enum SeedIDs {
        static let demoProjectID = UUID(uuidString: "A1111111-1111-4111-8111-111111111101") ?? UUID()
        static let scratchSessionID = UUID(uuidString: "B2222222-2222-4222-8222-222222222203") ?? UUID()
    }

    @MainActor
    func testColdLaunchWorkbenchRendersSeededDemoAndTransitionsSettings() {
        app.launch()

        let workbenchRoot = app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
        XCTAssertTrue(
            workbenchRoot.waitForExistence(timeout: 10.0),
            "Главное рабочее пространство (workbenchRoot) должно отрендериться после запуска"
        )

        let projectRow = app.element(UITestAccessibilityIDs.Projects.projectRow(SeedIDs.demoProjectID))
        XCTAssertTrue(
            projectRow.waitForExistence(timeout: 5.0),
            "Сидированный демо-проект 'AgenticFactory Demo' должен отображаться в каталоге"
        )

        // Переключаемся на вкладку Conversations, чтобы проверить сессию в разделе Scratch
        app.element(UITestAccessibilityIDs.Shell.leadingSidebarTab("conversations")).waitAndTap()

        let sessionRow = app.element(UITestAccessibilityIDs.Projects.sessionRow(SeedIDs.scratchSessionID))
        XCTAssertTrue(
            sessionRow.waitForExistence(timeout: 5.0),
            "Демо-сессия должна отображаться во вкладке Conversations"
        )

        // State-change assertion: before -> action -> after (Settings modal open & close)
        let settingsModal = app.element(UITestAccessibilityIDs.Settings.modal)
        XCTAssertFalse(settingsModal.exists, "Модальное окно настроек не должно быть открыто при старте")

        app.buttons[UITestAccessibilityIDs.Shell.settings].waitAndTap()
        XCTAssertTrue(
            settingsModal.waitForExistence(timeout: 5.0),
            "Модальное окно настроек должно открыться после нажатия на кнопку Settings"
        )

        settingsModal.buttons["xmark"].firstMatch.waitAndTap()
        settingsModal.waitForPredicate("exists == false", timeout: 5.0)
    }
}

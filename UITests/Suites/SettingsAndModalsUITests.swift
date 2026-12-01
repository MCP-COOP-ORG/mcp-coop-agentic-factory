// ABOUTME: UITests/Suites/SettingsAndModalsUITests.swift
// ROLE: UI-тесты всех 6 разделов настроек, Zero-Trust модальных окон (Dry-Run, Browser) и эскалаций безопасности.
// BOUNDARIES: Взаимодействие строго через SettingsAndModalsScreen, UITestBase и UITestAccessibilityIDs без sleep().
// CONTEXT: Проверяет переходы состояний модального роутера и конфигурации приложения в изолированном EN демо-профиле.

import Foundation
import XCTest

/// Набор UI-тестов для единого окна настроек и модальных окон Zero-Trust / эскалаций.
final class SettingsAndModalsUITests: UITestBase {
    private enum Constants {
        static let launchTimeout: TimeInterval = 10.0
        static let envKeyDemoModal = "MCP_COOP_UI_DEMO_MODAL"
    }

    @MainActor
    func testSettingsAllSixSectionsAndThemeCycle() {
        launchWorkbench()
        let screen = SettingsAndModalsScreen(app: app)
        screen.walkAllSixSettingsSections(pacing: 0)
    }

    @MainActor
    func testShadowDryRunReviewModalOpensAndDismisses() {
        launchWorkbench(demoModal: "dry-run")
        let screen = SettingsAndModalsScreen(app: app)
        screen.verifyAndDismissShadowDryRunModal()
    }

    @MainActor
    func testBrowserTakeoverModalOpensAndDismisses() {
        launchWorkbench(demoModal: "browser")
        let screen = SettingsAndModalsScreen(app: app)
        screen.verifyAndDismissBrowserTakeoverModal()
    }

    @MainActor
    func testCommandPermissionEscalationDeniesAndDismisses() {
        launchWorkbench(demoModal: "escalate-cmd")
        let screen = SettingsAndModalsScreen(app: app)
        screen.verifyAndResolveEscalationModal(allowOnce: false)
    }

    @MainActor
    func testUntrustedHookEscalationAllowsOnceAndDismisses() {
        launchWorkbench(demoModal: "escalate-hook")
        let screen = SettingsAndModalsScreen(app: app)
        screen.verifyAndResolveEscalationModal(allowOnce: true)
    }

    @MainActor
    func testMCPEscalationDeniesAndDismisses() {
        launchWorkbench(demoModal: "escalate-mcp")
        let screen = SettingsAndModalsScreen(app: app)
        screen.verifyAndResolveEscalationModal(allowOnce: false)
    }

    @MainActor
    private func launchWorkbench(demoModal: String? = nil) {
        if let demoModal {
            var env = app.launchEnvironment
            env[Constants.envKeyDemoModal] = demoModal
            app.launchEnvironment = env
        }
        app.launch()

        let workbenchRoot = app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
        XCTAssertTrue(
            workbenchRoot.waitForExistence(timeout: Constants.launchTimeout),
            "Главное рабочее пространство должно отрендериться после запуска"
        )
    }
}

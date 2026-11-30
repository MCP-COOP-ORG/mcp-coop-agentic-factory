// ABOUTME: UITests/Screens/SettingsAndModalsScreen.swift
// ROLE: Screen Object для тестирования всех 6 разделов настроек, Zero-Trust модальных окон и главы демо-тура.
// BOUNDARIES: Взаимодействие строго через XCUIApplication, app.element(_:) и UITestAccessibilityIDs; без Thread.sleep.
// CONTEXT: Инкапсулирует переиспользуемые действия и проверки состояния для SettingsAndModalsUITests и FullWorkbenchTourUITest.

import Foundation
import XCTest

/// Screen Object для единого окна настроек и модальных окон Zero-Trust / эскалаций безопасности.
@MainActor
struct SettingsAndModalsScreen {
    private enum Constants {
        static let defaultTimeout: TimeInterval = 5.0
        static let demoProjectID = UUID(uuidString: "A1111111-1111-4111-8111-111111111101") ?? UUID()
        static let demoModelOneID = UUID(uuidString: "C3333333-3333-4333-8333-333333333301") ?? UUID()
        static let demoConnectorID = "filesystem-mcp"
        static let closeButtonIdentifier = "xmark"
        static let chatTabSlug = "chat"

        static let demoModelTitle = "Claude 3.5 Haiku (Tour)"
        static let demoModelIdentifier = "anthropic/claude-3-5-haiku"

        static let slashDemoDryRun = "/demo-dry-run"
        static let slashDemoBrowser = "/demo-browser"
        static let slashDemoEscalateCmd = "/demo-escalate-cmd"
        static let slashDemoEscalateHook = "/demo-escalate-hook"
        static let slashDemoEscalateMCP = "/demo-escalate-mcp"

        static let engineeringModeControlID = UITestAccessibilityIDs.scopedID("settings", "engineeringModeControl")
        static let contextGraphModeControlID = UITestAccessibilityIDs.scopedID("settings", "contextGraphModeControl")
        static let rateLimitModeControlID = UITestAccessibilityIDs.scopedID("settings", "rateLimitModeControl")
        static let sandboxRoutingPolicyControlID = UITestAccessibilityIDs.scopedID("settings", "sandboxRoutingPolicyControl")
        static let quotaCPUStepperID = UITestAccessibilityIDs.scopedID("settings", "quotaCPUStepper")

        static let addModelInlineCardID = UITestAccessibilityIDs.scopedID("settings", "addModelInlineCard")
        static let modelTitleFieldID = UITestAccessibilityIDs.scopedID("settings", "modelTitleField")
        static let modelIdentifierFieldID = UITestAccessibilityIDs.scopedID("settings", "modelIdentifierField")
        static let modelSaveButtonID = UITestAccessibilityIDs.scopedID("settings", "modelSaveButton")

        static let editConnectorButtonID = UITestAccessibilityIDs.scopedID(
            "settings",
            "editConnectorButton",
            item: demoConnectorID
        )
        static let mcpServerKeyFieldID = UITestAccessibilityIDs.scopedID("settings", "mcpServerKeyField")
        static let mcpSaveButtonID = UITestAccessibilityIDs.scopedID("settings", "mcpSaveButton")

        static let projectTabID = UITestAccessibilityIDs.scopedID(
            "settings",
            "tabProject",
            item: demoProjectID.uuidString
        )
        static let projectTrustToggleID = UITestAccessibilityIDs.scopedID("settings", "projectTrustToggle")
        static let autoCleanScratchToggleID = UITestAccessibilityIDs.scopedID("settings", "autoCleanScratchToggle")
    }

    let app: XCUIApplication

    init(app: XCUIApplication) {
        self.app = app
    }

    // MARK: - Settings Modal Lifecycle

    func openSettings(
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let modal = app.element(UITestAccessibilityIDs.Settings.modal)
        XCTAssertFalse(modal.exists, "Окно настроек не должно быть открыто до нажатия Settings", file: file, line: line)

        app.element(UITestAccessibilityIDs.Shell.settings).waitAndTap(timeout: timeout, file: file, line: line)
        XCTAssertTrue(
            modal.waitForExistence(timeout: timeout),
            "Окно настроек должно открыться после нажатия на кнопку Settings",
            file: file,
            line: line
        )
    }

    func closeSettings(
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let modal = app.element(UITestAccessibilityIDs.Settings.modal)
        XCTAssertTrue(modal.exists, "Окно настроек должно быть открыто перед закрытием", file: file, line: line)

        modal.buttons[Constants.closeButtonIdentifier].firstMatch.waitAndTap(timeout: timeout, file: file, line: line)
        modal.waitForPredicate("exists == false", timeout: timeout, file: file, line: line)
    }

    // MARK: - Settings 6 Sections

    func exerciseGeneralTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Settings.generalTab).waitAndTap(timeout: timeout, file: file, line: line)

        cycleEnabledSegments(controlID: Constants.engineeringModeControlID, pacing: pacing, timeout: timeout, file: file, line: line)
        cycleEnabledSegments(controlID: Constants.contextGraphModeControlID, pacing: pacing, timeout: timeout, file: file, line: line)
        cycleEnabledSegments(controlID: Constants.rateLimitModeControlID, pacing: pacing, timeout: timeout, file: file, line: line)
        cycleEnabledSegments(controlID: Constants.sandboxRoutingPolicyControlID, pacing: pacing, timeout: timeout, file: file, line: line)

        let cpuStepper = app.element(Constants.quotaCPUStepperID)
        if cpuStepper.waitForExistence(timeout: timeout), cpuStepper.isHittable {
            let increment = cpuStepper.incrementArrows.firstMatch
            let decrement = cpuStepper.decrementArrows.firstMatch
            if increment.exists, decrement.exists {
                increment.waitAndTap(timeout: timeout, file: file, line: line)
                app.demoPause(pacing)
                decrement.waitAndTap(timeout: timeout, file: file, line: line)
            }
        }
    }

    func exerciseAppearanceTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Settings.appearanceTab).waitAndTap(timeout: timeout, file: file, line: line)
        XCTAssertTrue(
            app.element(UITestAccessibilityIDs.Settings.languageControl).waitForExistence(timeout: timeout),
            "Раздел Appearance должен отобразить переключатель языка",
            file: file,
            line: line
        )
        cycleEnabledSegments(
            controlID: UITestAccessibilityIDs.Settings.themeControl,
            pacing: pacing,
            timeout: timeout,
            file: file,
            line: line
        )
    }

    func exerciseModelsTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Settings.modelsTab).waitAndTap(timeout: timeout, file: file, line: line)
        let seededModelRow = app.element(UITestAccessibilityIDs.Settings.modelRow(Constants.demoModelOneID))
        XCTAssertTrue(
            seededModelRow.waitForExistence(timeout: timeout),
            "Раздел Models должен отобразить сидированную строку модели",
            file: file,
            line: line
        )

        let inlineCard = app.element(Constants.addModelInlineCardID)
        XCTAssertFalse(inlineCard.exists, "Форма добавления модели должна быть скрыта до нажатия + Add Model", file: file, line: line)

        app.element(UITestAccessibilityIDs.Settings.addModelButton).waitAndTap(timeout: timeout, file: file, line: line)
        XCTAssertTrue(inlineCard.waitForExistence(timeout: timeout), "Карточка добавления модели должна раскрыться", file: file, line: line)

        let titleField = app.element(Constants.modelTitleFieldID)
        app.pasteText(Constants.demoModelTitle, into: titleField, timeout: timeout, file: file, line: line)

        let identifierField = app.element(Constants.modelIdentifierFieldID)
        app.pasteText(Constants.demoModelIdentifier, into: identifierField, timeout: timeout, file: file, line: line)
        app.demoPause(pacing)

        app.element(Constants.modelSaveButtonID).waitAndTap(timeout: timeout, file: file, line: line)
        inlineCard.waitForPredicate("exists == false", timeout: timeout, file: file, line: line)

        let createdRowText = app.element(UITestAccessibilityIDs.Settings.modal).staticTexts[Constants.demoModelTitle].firstMatch
        XCTAssertTrue(
            createdRowText.waitForExistence(timeout: timeout),
            "Добавленная модель должна появиться в списке Models",
            file: file,
            line: line
        )
        app.demoPause(pacing)
    }

    func exerciseConnectorsTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Settings.connectorsTab).waitAndTap(timeout: timeout, file: file, line: line)
        let rowPrefix = UITestAccessibilityIDs.scopedID("settings", "connectorRow") + "."
        let seededConnector = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@", rowPrefix, Constants.demoConnectorID))
            .firstMatch
        XCTAssertTrue(
            seededConnector.waitForExistence(timeout: timeout),
            "Раздел Connectors должен отобразить сидированный MCP-коннектор filesystem-mcp",
            file: file,
            line: line
        )

        let editPrefix = UITestAccessibilityIDs.scopedID("settings", "editConnectorButton") + "."
        let editButton = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@", editPrefix, Constants.demoConnectorID))
            .firstMatch
        if editButton.waitForExistence(timeout: timeout), editButton.isHittable {
            editButton.waitAndTap(timeout: timeout, file: file, line: line)
            let serverKeyField = app.element(Constants.mcpServerKeyFieldID)
            XCTAssertTrue(
                serverKeyField.waitForExistence(timeout: timeout),
                "Инлайн-форма коннектора должна отобразиться при редактировании",
                file: file,
                line: line
            )
            app.demoPause(pacing)

            let modal = app.element(UITestAccessibilityIDs.Settings.modal)
            let buttons = modal.buttons.allElementsBoundByIndex
            if let saveIndex = buttons.lastIndex(where: { $0.identifier == Constants.mcpSaveButtonID }), saveIndex > 0 {
                buttons[saveIndex - 1].waitAndTap(timeout: timeout, file: file, line: line)
            }
        }
        app.demoPause(pacing)
    }

    func exerciseDemoProjectTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(Constants.projectTabID).waitAndTap(timeout: timeout, file: file, line: line)
        toggleCheckboxAndRestore(
            toggleID: Constants.projectTrustToggleID,
            description: "Переключатель доверия проекта AgenticFactory Demo",
            pacing: pacing,
            timeout: timeout,
            file: file,
            line: line
        )
    }

    func exerciseConversationsTab(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Settings.conversationsTab).waitAndTap(timeout: timeout, file: file, line: line)
        toggleCheckboxAndRestore(
            toggleID: Constants.autoCleanScratchToggleID,
            description: "Переключатель автоочистки scratch-сессий",
            pacing: pacing,
            timeout: timeout,
            file: file,
            line: line
        )
    }

    func walkAllSixSettingsSections(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        openSettings(timeout: timeout, file: file, line: line)
        exerciseGeneralTab(pacing: pacing, timeout: timeout, file: file, line: line)
        exerciseAppearanceTab(pacing: pacing, timeout: timeout, file: file, line: line)
        exerciseModelsTab(pacing: pacing, timeout: timeout, file: file, line: line)
        exerciseConnectorsTab(pacing: pacing, timeout: timeout, file: file, line: line)
        exerciseDemoProjectTab(pacing: pacing, timeout: timeout, file: file, line: line)
        exerciseConversationsTab(pacing: pacing, timeout: timeout, file: file, line: line)
        closeSettings(timeout: timeout, file: file, line: line)
    }

    // MARK: - Zero-Trust Modals & Escalations

    func verifyAndDismissShadowDryRunModal(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let modal = app.element(UITestAccessibilityIDs.SourceControl.shadowReviewModal)
        XCTAssertTrue(modal.waitForExistence(timeout: timeout), "Окно Shadow Dry-Run Review должно открыться", file: file, line: line)
        app.demoPause(pacing)
        modal.buttons[Constants.closeButtonIdentifier].firstMatch.waitAndTap(timeout: timeout, file: file, line: line)
        modal.waitForPredicate("exists == false", timeout: timeout, file: file, line: line)
    }

    func verifyAndDismissBrowserTakeoverModal(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let modal = app.element(UITestAccessibilityIDs.Diagnostics.browserModal)
        XCTAssertTrue(modal.waitForExistence(timeout: timeout), "Окно Browser Takeover должно открыться", file: file, line: line)
        app.demoPause(pacing)
        modal.buttons[Constants.closeButtonIdentifier].firstMatch.waitAndTap(timeout: timeout, file: file, line: line)
        modal.waitForPredicate("exists == false", timeout: timeout, file: file, line: line)
    }

    func verifyAndResolveEscalationModal(
        allowOnce: Bool,
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let container = app.element(UITestAccessibilityIDs.Modal.escalationContainer)
        XCTAssertTrue(container.waitForExistence(timeout: timeout), "Контейнер эскалации должен отобразиться", file: file, line: line)
        app.demoPause(pacing)

        let actionID = allowOnce
            ? UITestAccessibilityIDs.Modal.escalationAllowOnceButton
            : UITestAccessibilityIDs.Modal.escalationDenyButton
        app.element(actionID).waitAndTap(timeout: timeout, file: file, line: line)
        container.waitForPredicate("exists == false", timeout: timeout, file: file, line: line)
    }

    func triggerDemoSlashCommand(
        _ command: String,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.element(UITestAccessibilityIDs.Shell.centerMainTab(Constants.chatTabSlug))
            .waitAndTap(timeout: timeout, file: file, line: line)

        let editor = app.element(UITestAccessibilityIDs.PromptComposer.textEditor)
        app.pasteText(command, into: editor, timeout: timeout, file: file, line: line)

        let sendButton = app.element(UITestAccessibilityIDs.PromptComposer.sendStopButton)
        sendButton.waitForPredicate("isEnabled == true", timeout: timeout, file: file, line: line)
        sendButton.waitAndTap(timeout: timeout, file: file, line: line)
    }

    func exerciseAllZeroTrustModalsInSession(
        pacing: TimeInterval = 0,
        timeout: TimeInterval = Constants.defaultTimeout,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        triggerDemoSlashCommand(Constants.slashDemoDryRun, timeout: timeout, file: file, line: line)
        verifyAndDismissShadowDryRunModal(pacing: pacing, timeout: timeout, file: file, line: line)

        triggerDemoSlashCommand(Constants.slashDemoBrowser, timeout: timeout, file: file, line: line)
        verifyAndDismissBrowserTakeoverModal(pacing: pacing, timeout: timeout, file: file, line: line)

        triggerDemoSlashCommand(Constants.slashDemoEscalateCmd, timeout: timeout, file: file, line: line)
        verifyAndResolveEscalationModal(allowOnce: false, pacing: pacing, timeout: timeout, file: file, line: line)

        triggerDemoSlashCommand(Constants.slashDemoEscalateHook, timeout: timeout, file: file, line: line)
        verifyAndResolveEscalationModal(allowOnce: true, pacing: pacing, timeout: timeout, file: file, line: line)

        triggerDemoSlashCommand(Constants.slashDemoEscalateMCP, timeout: timeout, file: file, line: line)
        verifyAndResolveEscalationModal(allowOnce: false, pacing: pacing, timeout: timeout, file: file, line: line)
    }

    // MARK: - Demo Tour Chapter (EN-only)

    /// Глава единого EN-тура: все Zero-Trust модалки в сессии + обход всех 6 разделов Settings.
    func runTourChapter(pacing: TimeInterval) {
        XCTContext.runActivity(named: "Settings & Zero-Trust Modals") { _ in
            exerciseAllZeroTrustModalsInSession(pacing: pacing)
            walkAllSixSettingsSections(pacing: pacing)
        }
    }

    // MARK: - Private Helpers

    private func cycleEnabledSegments(
        controlID: String,
        pacing: TimeInterval,
        timeout: TimeInterval,
        file: StaticString,
        line: UInt
    ) {
        let control = app.element(controlID)
        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Контрол \(controlID) должен отображаться", file: file, line: line)

        let segments = control.buttons.allElementsBoundByIndex
        guard let initialIndex = segments.firstIndex(where: { $0.isSelected }) else {
            XCTFail("В \(controlID) должен быть выбран исходный сегмент", file: file, line: line)
            return
        }

        for index in segments.indices where index != initialIndex && segments[index].isEnabled {
            segments[index].waitAndTap(timeout: timeout, file: file, line: line)
            segments[index].waitForPredicate("isSelected == true", timeout: timeout, file: file, line: line)
            app.demoPause(pacing)
        }

        segments[initialIndex].waitAndTap(timeout: timeout, file: file, line: line)
        segments[initialIndex].waitForPredicate("isSelected == true", timeout: timeout, file: file, line: line)
    }

    private func toggleCheckboxAndRestore(
        toggleID: String,
        description: String,
        pacing: TimeInterval,
        timeout: TimeInterval,
        file: StaticString,
        line: UInt
    ) {
        let toggle = app.element(toggleID)
        XCTAssertTrue(toggle.waitForExistence(timeout: timeout), "\(description) должен отображаться", file: file, line: line)

        let initialValue = toggle.value as? Int
        toggle.waitAndTap(timeout: timeout, file: file, line: line)
        if let initialValue {
            let flipped = initialValue == 0 ? 1 : 0
            toggle.waitForPredicate("value == %@", args: [flipped], timeout: timeout, file: file, line: line)
            app.demoPause(pacing)
            toggle.waitAndTap(timeout: timeout, file: file, line: line)
            toggle.waitForPredicate("value == %@", args: [initialValue], timeout: timeout, file: file, line: line)
        } else {
            app.demoPause(pacing)
            toggle.waitAndTap(timeout: timeout, file: file, line: line)
        }
    }
}

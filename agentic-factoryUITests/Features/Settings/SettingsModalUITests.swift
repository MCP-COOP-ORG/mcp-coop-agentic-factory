//
//  SettingsModalUITests.swift
//  agentic-factoryUITests
//  Features/Settings
//  Интеграционные UI-тесты открытия и закрытия модального окна настроек (XCUITest / Zero Magic Strings & Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SettingsModalUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Проверяет открытие модального окна Settings и его закрытие по кнопке крестика.
    @MainActor
    func testOpenAndCloseSettingsModal() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.activate()

        let settingsButton = app.buttons[UITestTokens.IDs.settingsButton].firstMatch
        XCTAssertTrue(
            settingsButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка Settings должна быть внизу сайдбара"
        )
        settingsButton.click()

        let closeButton = app.buttons[UITestTokens.IDs.settingsCloseButton].firstMatch
        XCTAssertTrue(
            closeButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В модальном окне настроек должна быть кнопка закрытия"
        )
        closeButton.click()

        let modalDisappeared = NSPredicate(format: UITestTokens.Predicates.doesNotExist)
        expectation(for: modalDisappeared, evaluatedWith: closeButton)
        waitForExpectations(timeout: UITestTokens.transitionWaitTimeout)
    }
}

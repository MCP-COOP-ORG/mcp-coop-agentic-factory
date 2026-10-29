//
//  SettingsModalUITests.swift
//  agentic-factoryUITests
//  Features/Settings
//  Интеграционные UI-тесты открытия и закрытия модального окна настроек и разделов General / Appearance (XCUITest)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SettingsModalUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Проверяет открытие модального окна Settings (по умолчанию General), переход в Appearance, переключение темы, дропдаун языка и закрытие.
    @MainActor
    func testOpenSettingsNavigateGeneralAndAppearanceAndCloseModal() throws {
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

        // Проверяем, что первой открывается вкладка General
        let navGeneralButton = app.buttons[UITestTokens.IDs.settingsNavGeneral].firstMatch
        XCTAssertTrue(
            navGeneralButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В левой колонке настроек первым должен отображаться пункт General"
        )
        let generalTitle = app.staticTexts[UITestTokens.IDs.settingsGeneralTitle].firstMatch
        XCTAssertTrue(
            generalTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В правой колонке настроек по умолчанию должен отображаться заголовок раздела General"
        )

        // Переходим во вкладку Appearance
        let navAppearanceButton = app.buttons[UITestTokens.IDs.settingsNavAppearance].firstMatch
        XCTAssertTrue(
            navAppearanceButton.exists,
            "В левой колонке настроек должен отображаться пункт Appearance"
        )
        navAppearanceButton.click()

        // Проверяем заголовок страницы Appearance
        let appearanceTitle = app.staticTexts[UITestTokens.IDs.settingsAppearanceTitle].firstMatch
        XCTAssertTrue(
            appearanceTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После клика по Appearance должен отображаться заголовок раздела Appearance"
        )

        // Проверяем наличие и кликабельность кнопок выбора темы (Light -> Warm Graphite -> System)
        let lightThemeButton = app.buttons[UITestTokens.IDs.settingsThemeLightButton].firstMatch
        let warmGraphiteThemeButton = app.buttons[UITestTokens.IDs.settingsThemeWarmGraphiteButton].firstMatch
        let systemThemeButton = app.buttons[UITestTokens.IDs.settingsThemeSystemButton].firstMatch

        XCTAssertTrue(lightThemeButton.exists, "Кнопка светлой темы должна существовать")
        XCTAssertTrue(warmGraphiteThemeButton.exists, "Кнопка тёмной темы должна существовать")
        XCTAssertTrue(systemThemeButton.exists, "Кнопка системной темы должна существовать")

        lightThemeButton.click()
        warmGraphiteThemeButton.click()
        systemThemeButton.click()

        // Проверяем наличие системного дропдауна выбора языка
        let languagePicker = app.popUpButtons[UITestTokens.IDs.settingsLanguagePicker].firstMatch
        XCTAssertTrue(
            languagePicker.exists,
            "В разделе Appearance должен отображаться системный дропдаун выбора языка"
        )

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

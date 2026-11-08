//
//  SettingsModalUITests.swift
//  agentic-factoryUITests
//  Features/Settings
//  Изолированные UI-тесты открытия и закрытия модального окна настроек, подгрупп и разделов (SRP / SOLID / DRY)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SettingsModalUITests: BaseUITestCase {

    /// Проверяет открытие модального окна Settings, наличие подгрупп (Settings, Projects с «…», Not in Project),
    /// переключение между General, Appearance и Conversations, а также закрытие окна.
    @MainActor
    func testOpenSettingsNavigateSubgroupsAndCloseModal() throws {
        let app = launchApp()

        let settingsButton = app.buttons[UITestTokens.IDs.settingsButton].firstMatch
        XCTAssertTrue(
            settingsButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка Settings должна быть внизу сайдбара"
        )
        settingsButton.click()

        // Проверяем наличие заголовков всех трёх подгрупп и плейсхолдера «…» в пустой подгруппе Projects
        XCTAssertTrue(
            app.staticTexts[UITestTokens.IDs.settingsGroupHeaderSettings].firstMatch
                .waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Должен отображаться заголовок подгруппы Settings"
        )
        XCTAssertTrue(
            app.staticTexts[UITestTokens.IDs.settingsGroupHeaderProjects].firstMatch.exists,
            "Должен отображаться заголовок подгруппы Projects"
        )
        XCTAssertTrue(
            app.staticTexts[UITestTokens.IDs.settingsGroupEmptyPlaceholder].firstMatch.exists,
            "В пустой подгруппе Projects должен отображаться плейсхолдер троеточия «…»"
        )
        XCTAssertTrue(
            app.staticTexts[UITestTokens.IDs.settingsGroupHeaderNotInProject].firstMatch.exists,
            "Должен отображаться заголовок подгруппы Not in Project"
        )

        // Проверяем, что первой открывается вкладка General
        let navGeneralButton = app.buttons[UITestTokens.IDs.settingsNavGeneral].firstMatch
        XCTAssertTrue(navGeneralButton.exists, "В подгруппе Settings должен быть пункт General")
        let generalTitle = app.staticTexts[UITestTokens.IDs.settingsGeneralTitle].firstMatch
        XCTAssertTrue(
            generalTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В правой колонке настроек по умолчанию должен отображаться заголовок раздела General"
        )

        // Переходим во вкладку Appearance
        let navAppearanceButton = app.buttons[UITestTokens.IDs.settingsNavAppearance].firstMatch
        XCTAssertTrue(navAppearanceButton.exists, "В подгруппе Settings должен быть пункт Appearance")
        navAppearanceButton.click()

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

        // Проверяем наличие системного дропдауна выбора языка и меню внешней IDE (AC-6)
        let languagePicker = app.popUpButtons[UITestTokens.IDs.settingsLanguagePicker].firstMatch
        XCTAssertTrue(
            languagePicker.exists,
            "В разделе Appearance должен отображаться системный дропдаун выбора языка"
        )
        let externalIDEPicker = app.descendants(matching: .any)[UITestTokens.IDs.settingsExternalIDEPicker].firstMatch
        XCTAssertTrue(
            externalIDEPicker.exists,
            "В разделе Appearance должен отображаться дропдаун выбора внешней IDE (AC-6)"
        )

        // Переходим во вкладку Models в подгруппе Settings (AC-3)
        let navModelsButton = app.buttons[UITestTokens.IDs.settingsNavModels].firstMatch
        XCTAssertTrue(navModelsButton.exists, "В подгруппе Settings должен быть пункт Models")
        navModelsButton.click()

        let modelsTitle = app.staticTexts[UITestTokens.IDs.settingsModelsTitle].firstMatch
        XCTAssertTrue(
            modelsTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После клика по Models должен отображаться заголовок раздела Models"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[UITestTokens.IDs.settingsModelsCatalogTable].firstMatch.exists,
            "В разделе Models должна отображаться таблица каталога моделей"
        )
        XCTAssertTrue(
            app.textFields[UITestTokens.IDs.settingsModelsTitleField].firstMatch.exists,
            "В форме добавления модели должно быть поле Title"
        )
        XCTAssertTrue(
            app.textFields[UITestTokens.IDs.settingsModelsProviderField].firstMatch.exists,
            "В форме добавления модели должно быть поле Provider"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[UITestTokens.IDs.settingsModelsProviderSuggestionsBar].firstMatch.exists,
            "Под полем Provider должна отображаться панель Top-5 пресетов провайдеров"
        )
        XCTAssertTrue(
            app.textFields[UITestTokens.IDs.settingsModelsModelIDField].firstMatch.exists,
            "В форме добавления модели должно быть поле Model ID"
        )
        XCTAssertTrue(
            app.secureTextFields[UITestTokens.IDs.settingsModelsAPIKeyField].firstMatch.exists,
            "В форме добавления модели должно быть защищённое поле API Key"
        )

        // Переходим во вкладку Connectors в подгруппе Settings (AC-10)
        let navConnectorsButton = app.buttons[UITestTokens.IDs.settingsNavConnectors].firstMatch
        XCTAssertTrue(navConnectorsButton.exists, "В подгруппе Settings должен быть пункт Connectors")
        navConnectorsButton.click()

        let connectorsTitle = app.staticTexts[UITestTokens.IDs.settingsConnectorsTitle].firstMatch
        XCTAssertTrue(
            connectorsTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После клика по Connectors должен отображаться заголовок раздела Connectors"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[UITestTokens.IDs.settingsConnectorsPresetsGrid].firstMatch.exists,
            "В разделе Connectors должна отображаться витрина популярных пресетов MCP"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)[UITestTokens.IDs.settingsConnectorsAddForm].firstMatch.exists,
            "В разделе Connectors должна отображаться форма добавления коннектора"
        )
        let connectorNameField = app.textFields[UITestTokens.IDs.settingsConnectorsNameField].firstMatch
        XCTAssertTrue(connectorNameField.exists, "В форме коннектора должно быть поле Server Key")

        // Проверяем автозаполнение формы при клике по карточке пресета GitHub MCP
        let githubPresetCard = app.buttons[UITestTokens.IDs.settingsConnectorsPresetGitHub].firstMatch
        if githubPresetCard.exists {
            githubPresetCard.click()
            XCTAssertEqual(
                connectorNameField.value as? String,
                UITestTokens.Titles.presetGitHubKey,
                "Клик по карточке пресета GitHub MCP должен автозаполнять поле Server Key значением 'github'"
            )
        }

        // Переходим во вкладку Conversations в подгруппе Not in Project
        let navConversationsButton = app.buttons[UITestTokens.IDs.settingsNavConversations].firstMatch
        XCTAssertTrue(navConversationsButton.exists, "В подгруппе Not in Project должен быть пункт Conversations")
        navConversationsButton.click()

        let conversationsTitle = app.staticTexts[UITestTokens.IDs.settingsConversationsTitle].firstMatch
        XCTAssertTrue(
            conversationsTitle.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После клика по Conversations должен отображаться заголовок раздела Conversations"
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

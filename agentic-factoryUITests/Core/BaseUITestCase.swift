//
//  BaseUITestCase.swift
//  agentic-factoryUITests
//  Core
//  Базовый класс для всех UI-тестов с единой настройкой изолированного окружения и запуском приложения (DRY / SOLID / Zero Boilerplate)
//

import AppKit
import XCTest

/// Общий базовый класс для всех XCUITest-сьютов проекта.
/// Инкапсулирует остановку при первой ошибке (`continueAfterFailure = false`), изолированную папку профиля `MCP_COOP_PROFILE_ROOT`
/// и стандартизированный запуск приложения в английской локали.
class BaseUITestCase: XCTestCase {
    private var isolatedProfileRootURL: URL?

    /// Корневая папка изолированного профиля текущего теста (`MCP_COOP_PROFILE_ROOT`) для подготовки фикстур до `launchApp()`.
    var profileRootURL: URL? {
        isolatedProfileRootURL
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
        let tempProfileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UITestTokens.isolatedProfileTempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempProfileURL, withIntermediateDirectories: true)
        isolatedProfileRootURL = tempProfileURL
    }

    override func tearDownWithError() throws {
        if let isolatedProfileRootURL {
            try? FileManager.default.removeItem(at: isolatedProfileRootURL)
        }
        isolatedProfileRootURL = nil
        try super.tearDownWithError()
    }

    /// Запускает и активирует тестируемое приложение в фиксированной английской локали и изолированном профиле.
    @MainActor
    @discardableResult
    func launchApp(extraEnvironment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += UITestTokens.launchArguments
        if let isolatedProfileRootURL {
            app.launchEnvironment[UITestTokens.envKeyProfileRootOverride] = isolatedProfileRootURL.path
        }
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        app.activate()
        return app
    }

    /// Ожидает исчезновения элемента из дерева доступности в течение заданного таймаута (DRY).
    @MainActor
    func waitForDisappearance(
        of element: XCUIElement,
        timeout: TimeInterval = UITestTokens.transitionWaitTimeout
    ) -> Bool {
        let predicate = NSPredicate(format: UITestTokens.Predicates.doesNotExist)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Вставляет произвольный ASCII/Unicode текст в активное поле ввода через `NSPasteboard` и меню `Edit -> Paste`,
    /// обеспечивая 100% независимость от активной системной раскладки клавиатуры macOS (`RU` / `EN` — `DRY`).
    @MainActor
    func pasteIntoFocusedInput(_ text: String, in app: XCUIApplication, replaceExisting: Bool = false) {
        if replaceExisting {
            app.menuBars
                .menuBarItems[UITestTokens.Menus.edit]
                .menuItems[UITestTokens.Menus.selectAll]
                .click()
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        app.menuBars
            .menuBarItems[UITestTokens.Menus.edit]
            .menuItems[UITestTokens.Menus.paste]
            .click()
    }
}

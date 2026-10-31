//
//  BaseUITestCase.swift
//  agentic-factoryUITests
//  Core
//  Базовый класс для всех UI-тестов с единой настройкой окружения и запуском приложения (DRY / SOLID / Zero Boilerplate)
//

import XCTest

/// Общий базовый класс для всех XCUITest-сьютов проекта.
/// Инкапсулирует остановку при первой ошибке (`continueAfterFailure = false`) и стандартизированный запуск приложения в английской локали.
class BaseUITestCase: XCTestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    /// Запускает и активирует тестируемое приложение в фиксированной английской локали.
    @MainActor
    @discardableResult
    func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
}

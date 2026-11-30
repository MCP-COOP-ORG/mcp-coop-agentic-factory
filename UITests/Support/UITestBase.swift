// ABOUTME: UITests/Support/UITestBase.swift
// ROLE: Базовый класс XCTestCase для UI-автотестов с поддержкой изолированного профиля, демо-режима и ожидания предикатов.
// BOUNDARIES: Запрещены синхронные Thread.sleep вне параметров демо-пейсинга; управление жизненным циклом XCUIApplication.
// CONTEXT: Фундамент тестового раннера macOS, гарантирующий изоляцию Keychain, временный профиль и строгие проверки селекторов.

import AppKit
import Foundation
import XCTest

/// Базовый класс для UI-тестов macOS приложения AgenticFactoryApp.
class UITestBase: XCTestCase {
    private enum Constants {
        static let defaultTimeout: TimeInterval = 5.0
        static let defaultPacing: TimeInterval = 0.0
    }

    @MainActor private(set) var app: XCUIApplication!
    private(set) var tempProfileURL: URL!

    var demoPacing: TimeInterval {
        guard let raw = ProcessInfo.processInfo.environment["MCP_COOP_DEMO_PACING"],
              let value = TimeInterval(raw),
              value > 0 else {
            return Constants.defaultPacing
        }
        return value
    }

    @MainActor
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false

        let tempID = UUID().uuidString
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("mcp-coop-uitest-\(tempID)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        tempProfileURL = tempDir

        let application = XCUIApplication()
        configureEnvironment(for: application, profileRoot: tempDir.path, pacing: demoPacing)
        app = application
    }

    @MainActor
    override func tearDown() async throws {
        if let tempProfileURL {
            try? FileManager.default.removeItem(at: tempProfileURL)
        }
        app = nil
        try await super.tearDown()
    }

    /// Настраивает изолированное окружение тестового приложения.
    @MainActor
    func configureEnvironment(
        for application: XCUIApplication,
        profileRoot: String,
        enableDemoSeed: Bool = true,
        locale: String = "en",
        pacing: TimeInterval = Constants.defaultPacing
    ) {
        var env = application.launchEnvironment
        env["MCP_COOP_PROFILE_ROOT"] = profileRoot
        env["MCP_COOP_DISABLE_KEYCHAIN"] = "1"
        if enableDemoSeed {
            env["MCP_COOP_UI_DEMO_SEED"] = "1"
        }
        env["MCP_COOP_UI_LOCALE"] = locale
        env["MCP_COOP_DEMO_PACING"] = String(pacing)
        application.launchEnvironment = env
        application.launchArguments += [
            "-ApplePersistenceIgnoreState", "YES",
            "-NSQuitAlwaysKeepsWindows", "NO"
        ]
    }

    /// Запускает приложение, активирует главное окно и разворачивает его при недостаточной ширине.
    @MainActor
    func launchAndPrepareWindow(
        timeout: TimeInterval = 10.0,
        minWidth: CGFloat = 1380,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        app.launch()
        app.activate()

        let mainWindow = app.windows.firstMatch
        let windowReady = mainWindow.waitForExistence(timeout: timeout)
        XCTAssertTrue(
            windowReady,
            "Главное окно приложения должно появиться после запуска",
            file: file,
            line: line
        )
        app.expandMainWindowIfNeeded(minWidth: minWidth)
    }
}

// MARK: - XCUIElement Extensions

extension XCUIElement {
    /// Ожидает доступности элемента и выполняет клик без жестких Thread.sleep.
    @MainActor
    @discardableResult
    func waitAndTap(timeout: TimeInterval = 5.0, file: StaticString = #file, line: UInt = #line) -> XCUIElement {
        let exists = waitForExistence(timeout: timeout)
        XCTAssertTrue(exists, "Элемент не появился за отведенное время: \(description)", file: file, line: line)
        if isHittable {
            click()
        } else {
            coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
        return self
    }

    /// Ожидает выполнения предиката для элемента.
    @MainActor
    @discardableResult
    func waitForPredicate(
        _ format: String,
        args: [Any]? = nil,
        timeout: TimeInterval = 5.0,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Bool {
        let predicate = NSPredicate(format: format, argumentArray: args)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        let success = result == .completed
        XCTAssertTrue(success, "Предикат '\(format)' не выполнился за \(timeout)с для: \(description)", file: file, line: line)
        return success
    }
}

// MARK: - XCUIApplication Extensions

extension XCUIApplication {
    /// Универсальный поиск любого SwiftUI-элемента (Group, Button, TextField и др.) по accessibilityIdentifier.
    @MainActor
    func element(_ id: String) -> XCUIElement {
        descendants(matching: .any)[id].firstMatch
    }

    /// Разворачивает главное окно на рабочий стол, если его ширина меньше `minWidth`.
    @MainActor
    func expandMainWindowIfNeeded(minWidth: CGFloat = 1380) {
        let mainWindow = windows.firstMatch
        guard mainWindow.exists, mainWindow.frame.width < minWidth else { return }
        let zoomButton = mainWindow.buttons[XCUIIdentifierZoomWindow]
        if zoomButton.exists, zoomButton.isHittable {
            zoomButton.click()
            return
        }
        let fullScreenButton = mainWindow.buttons[XCUIIdentifierFullScreenWindow]
        if fullScreenButton.exists, fullScreenButton.isHittable {
            XCUIElement.perform(withKeyModifiers: .option) {
                fullScreenButton.click()
            }
        }
    }

    /// Управляемая демо-пауза исключительно для видеозаписи или визуальной демонстрации.
    @MainActor
    func demoPause(_ duration: TimeInterval) {
        guard duration > 0 else { return }
        let expectation = XCTestExpectation(description: "Demo pacing pause")
        _ = XCTWaiter().wait(for: [expectation], timeout: duration)
    }

    /// Вставляет произвольный текст через буфер обмена и системное меню `paste:`, независимо от раскладки клавиатуры.
    @MainActor
    func pasteText(
        _ text: String,
        into element: XCUIElement,
        timeout: TimeInterval = 5.0,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        activate()
        let exists = element.waitForExistence(timeout: timeout)
        XCTAssertTrue(exists, "Элемент ввода не появился: \(element.description)", file: file, line: line)
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).click()

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let editMenuBarItem = menuBars.firstMatch.menuBarItems.element(boundBy: 3)
        editMenuBarItem.click()
        let pasteItem = editMenuBarItem.menuItems["paste:"].firstMatch
        pasteItem.waitAndTap(timeout: timeout, file: file, line: line)
    }
}

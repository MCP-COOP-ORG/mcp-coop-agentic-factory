// ABOUTME: UITests/Screens/ChatAndComposerScreen.swift
// ROLE: Экранный объект для ленты чата, аккордеона шагов, якорной полосы, slash/@-палитр и композера промпта.
// BOUNDARIES: Взаимодействие строго через XCUIApplication, UITestAccessibilityIDs и app.element(_:); без sleep().
// CONTEXT: Инкапсулирует сценарии UI-тестов и главу демо-тура для FeatureChat в одном окне.

import Foundation
import XCTest

/// Экранный объект для ленты чата и композера промпта.
@MainActor
struct ChatAndComposerScreen {
    private enum Constants {
        static let defaultTimeout: TimeInterval = 5.0
        static let launchTimeout: TimeInterval = 10.0
        static let chatTabSlug = "chat"
        static let mockReplyPrefix = "Mock Agent: Processed prompt successfully in demo mode — "
        static let seededStepTitle = "Read Project Topology"
        static let tourDemoPrompt = "4201"
        static let planKeyword = "plan"
        static let grillMeKeyword = "grill"
    }

    let app: XCUIApplication

    init(app: XCUIApplication) {
        self.app = app
    }

    // MARK: - Элементы

    var workbenchRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
    }

    var chatTabButton: XCUIElement {
        app.element(UITestAccessibilityIDs.Shell.centerMainTab(Constants.chatTabSlug))
    }

    var timeline: XCUIElement {
        app.element(UITestAccessibilityIDs.Chat.timeline)
    }

    var textEditor: XCUIElement {
        let textView = app.textViews[UITestAccessibilityIDs.PromptComposer.textEditor].firstMatch
        return textView.exists ? textView : app.element(UITestAccessibilityIDs.PromptComposer.textEditor)
    }

    var sendStopButton: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.sendStopButton)
    }

    var permissionModeChip: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.permissionModeChip)
    }

    var addContextButton: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.addContextButton)
    }

    var addContextFiles: XCUIElement {
        app.element(UITestAccessibilityIDs.scopedID("composer", "addContextFiles"))
    }

    var addContextImages: XCUIElement {
        app.element(UITestAccessibilityIDs.scopedID("composer", "addContextImages"))
    }

    var slashPalette: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.slashPalette)
    }

    var atMentionPalette: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.atMentionPalette)
    }

    var stickyReadOnlyChip: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.stickyReadOnlyChip)
    }

    var stickyReadOnlyDismissButton: XCUIElement {
        app.element(UITestAccessibilityIDs.PromptComposer.stickyReadOnlyDismissButton)
    }

    var firstTurnBubble: XCUIElement {
        firstElementWithPrefix(UITestAccessibilityIDs.scopedID("chat", "turn") + ".")
    }

    var firstStepsAccordion: XCUIElement {
        let prefix = UITestAccessibilityIDs.scopedID("chat", "stepsAccordion") + "."
        return app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
    }

    var firstAnchorRailItem: XCUIElement {
        firstElementWithPrefix(UITestAccessibilityIDs.scopedID("chat", "anchorRailItem") + ".")
    }

    var firstSlashPaletteOption: XCUIElement {
        firstElementWithPrefix(UITestAccessibilityIDs.scopedID("composer", "slashPaletteOption") + ".")
    }

    func permissionModeOption(_ rawMode: String) -> XCUIElement {
        app.element(UITestAccessibilityIDs.scopedID("composer", "permissionModeOption", item: rawMode))
    }

    func textMatching(_ substring: String) -> XCUIElement {
        let predicate = NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", substring, substring)
        return app.staticTexts.matching(predicate).firstMatch
    }

    func anyElementMatching(_ substring: String) -> XCUIElement {
        let predicate = NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", substring, substring)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func firstElementWithPrefix(_ prefix: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
    }

    // MARK: - Навигация и проверки ленты

    /// Ожидает готовности рабочего пространства и открывает вкладку чата.
    @discardableResult
    func ensureChatTimelineVisible(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        XCTAssertTrue(
            workbenchRoot.waitForExistence(timeout: Constants.launchTimeout),
            "Рабочее пространство не загрузилось",
            file: file,
            line: line
        )
        if chatTabButton.exists {
            chatTabButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        }
        XCTAssertTrue(
            timeline.waitForExistence(timeout: Constants.defaultTimeout),
            "Лента чата не отобразилась",
            file: file,
            line: line
        )
        return self
    }

    /// Раскрывает и сворачивает аккордеон шагов агента с проверкой изменения состояния.
    @discardableResult
    func verifyStepsAccordionToggle(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        let prefix = UITestAccessibilityIDs.scopedID("chat", "stepsAccordion") + "."
        let accordionRoot = firstElementWithPrefix(prefix)
        XCTAssertTrue(
            accordionRoot.waitForExistence(timeout: Constants.defaultTimeout),
            "Аккордеон шагов должен присутствовать в сидированном ответе",
            file: file,
            line: line
        )
        let stepButton = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", Constants.seededStepTitle))
            .firstMatch
        let wasExpanded = stepButton.exists

        tapStepsAccordionToggle(prefix: prefix, file: file, line: line)
        stepButton.waitForPredicate(
            wasExpanded ? "exists == false" : "exists == true",
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )

        tapStepsAccordionToggle(prefix: prefix, file: file, line: line)
        stepButton.waitForPredicate(
            wasExpanded ? "exists == true" : "exists == false",
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )
        return self
    }

    private func tapStepsAccordionToggle(
        prefix: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let directButton = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
        if directButton.exists {
            directButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        } else {
            firstElementWithPrefix(prefix).buttons.firstMatch
                .waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        }
    }

    /// Проверяет наличие якорной полосы промптов и клик по якорю при его видимости.
    @discardableResult
    func verifyAnchorRailIfVisible(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        let anchor = firstAnchorRailItem
        if anchor.waitForExistence(timeout: 2.0) {
            anchor.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
            XCTAssertTrue(
                timeline.exists,
                "Лента чата должна оставаться видимой после навигации по якорю",
                file: file,
                line: line
            )
        }
        return self
    }

    // MARK: - Действия композера

    /// Фокусирует редактор композера и вводит текст через активное окно приложения.
    @discardableResult
    func focusAndTypePrompt(
        _ text: String,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        app.activate()
        let editor = app.element(UITestAccessibilityIDs.PromptComposer.textEditor)
        XCTAssertTrue(
            editor.waitForExistence(timeout: Constants.defaultTimeout),
            "Редактор композера должен присутствовать",
            file: file,
            line: line
        )
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)).click()
        app.typeText(text)
        return self
    }

    /// Переключает режим локальных разрешений через чип композера и проверяет смену метки.
    @discardableResult
    func switchPermissionMode(
        to rawMode: String,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        XCTAssertTrue(
            permissionModeChip.waitForExistence(timeout: Constants.defaultTimeout),
            "Чип режима разрешений должен отображаться",
            file: file,
            line: line
        )
        let previousLabel = permissionModeChip.label
        permissionModeChip.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)

        let option = permissionModeOption(rawMode)
        option.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)

        permissionModeChip.waitForPredicate(
            "label != %@",
            args: [previousLabel],
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )
        return self
    }

    /// Открывает поповер добавления контекста и закрывает его без вызова системного диалога.
    @discardableResult
    func inspectAddContextPopover(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        addContextButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        XCTAssertTrue(
            addContextFiles.waitForExistence(timeout: Constants.defaultTimeout),
            "Опция добавления файлов должна отображаться в поповере контекста",
            file: file,
            line: line
        )
        XCTAssertTrue(
            addContextImages.waitForExistence(timeout: Constants.defaultTimeout),
            "Опция добавления изображений должна отображаться в поповере контекста",
            file: file,
            line: line
        )
        app.typeKey(.escape, modifierFlags: [])
        addContextFiles.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        return self
    }

    /// Отправляет набранный промпт и проверяет появление сообщения пользователя и офлайн-ответа мока.
    @discardableResult
    func sendPromptAndVerifyOfflineMockReply(
        _ prompt: String,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        sendStopButton.waitForPredicate(
            "isEnabled == true",
            timeout: Constants.defaultTimeout,
            file: file,
            line: line
        )
        sendStopButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)

        let userText = textMatching(prompt)
        XCTAssertTrue(
            userText.waitForExistence(timeout: Constants.defaultTimeout),
            "Отправленный промпт должен появиться в ленте чата",
            file: file,
            line: line
        )

        let expectedReply = Constants.mockReplyPrefix + prompt
        let mockReply = textMatching(expectedReply)
        XCTAssertTrue(
            mockReply.waitForExistence(timeout: Constants.defaultTimeout),
            "Детерминированный офлайн-ответ мока должен отрендериться в ленте чата",
            file: file,
            line: line
        )
        return self
    }

    /// Открывает палитру `/` команд, выбирает команду и проверяет закрытие палитры.
    @discardableResult
    func openSlashPaletteAndSelectFirst(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        focusAndTypePrompt("/", file: file, line: line)
        XCTAssertTrue(
            slashPalette.waitForExistence(timeout: Constants.defaultTimeout),
            "Палитра slash-команд должна открыться после ввода '/'",
            file: file,
            line: line
        )
        let option = firstSlashPaletteOption
        let buttonFallback = slashPalette.descendants(matching: .button).firstMatch
        if option.waitForExistence(timeout: 2.0) {
            option.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        } else if buttonFallback.waitForExistence(timeout: 2.0) {
            buttonFallback.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        } else {
            app.typeKey(.return, modifierFlags: [])
        }
        slashPalette.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        return self
    }

    /// Открывает палитру `@`-упоминаний, закрывает её через Escape и очищает триггер.
    @discardableResult
    func openAtMentionPaletteAndDismiss(
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        focusAndTypePrompt("@", file: file, line: line)
        XCTAssertTrue(
            atMentionPalette.waitForExistence(timeout: Constants.defaultTimeout),
            "Палитра @-упоминаний должна открыться после ввода '@'",
            file: file,
            line: line
        )
        app.typeKey(.escape, modifierFlags: [])
        atMentionPalette.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        app.typeKey(.delete, modifierFlags: [])
        sendStopButton.waitForPredicate("isEnabled == false", timeout: Constants.defaultTimeout, file: file, line: line)
        return self
    }

    /// Активирует интерактивный slash-режим (`/plan` или `/grill-me`), проверяет чип и сбрасывает его.
    @discardableResult
    func activateAndDismissStickySlashMode(
        commandKeyword: String,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        let editor = app.element(UITestAccessibilityIDs.PromptComposer.textEditor)
        XCTAssertTrue(
            editor.waitForExistence(timeout: Constants.defaultTimeout),
            "Редактор композера должен присутствовать",
            file: file,
            line: line
        )
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)).click()
        app.typeText("/")
        XCTAssertTrue(
            slashPalette.waitForExistence(timeout: 3.0),
            "Палитра slash-команд должна открыться после ввода '/'",
            file: file,
            line: line
        )

        let option = slashPalette.descendants(matching: .button)
            .matching(NSPredicate(format: "identifier CONTAINS[c] %@ OR label CONTAINS[c] %@", commandKeyword, commandKeyword))
            .firstMatch
        option.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        slashPalette.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)

        sendStopButton.waitForPredicate("isEnabled == true", timeout: Constants.defaultTimeout, file: file, line: line)
        sendStopButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)

        XCTAssertTrue(
            stickyReadOnlyChip.waitForExistence(timeout: Constants.defaultTimeout),
            "Чип Read-Only должен появиться после активации '\(commandKeyword)'",
            file: file,
            line: line
        )
        stickyReadOnlyDismissButton.waitAndTap(timeout: Constants.defaultTimeout, file: file, line: line)
        stickyReadOnlyChip.waitForPredicate("exists == false", timeout: Constants.defaultTimeout, file: file, line: line)
        return self
    }

    // MARK: - Глава демо-тура

    /// Выполняет сценарий главы демо-тура (EN): лента, @-меню, /plan, /grill-me и отправка промпта.
    @discardableResult
    func runTourChapter(
        pacing: TimeInterval,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Self {
        XCTContext.runActivity(named: "Chat: Inspect Seeded Timeline & Steps Accordion") { _ in
            ensureChatTimelineVisible(file: file, line: line)
            XCTAssertTrue(
                firstTurnBubble.waitForExistence(timeout: Constants.defaultTimeout),
                "Сидированная лента должна содержать хотя бы один ход",
                file: file,
                line: line
            )
            verifyStepsAccordionToggle(file: file, line: line)
            verifyAnchorRailIfVisible(file: file, line: line)
            app.demoPause(pacing)
        }

        XCTContext.runActivity(named: "Composer: @mention Palette & Permission Mode") { _ in
            openAtMentionPaletteAndDismiss(file: file, line: line)
            switchPermissionMode(to: "requestReview", file: file, line: line)
            switchPermissionMode(to: "defaultMode", file: file, line: line)
            app.demoPause(pacing)
        }

        XCTContext.runActivity(named: "Composer: Interactive /plan & /grill-me Modes") { _ in
            activateAndDismissStickySlashMode(commandKeyword: Constants.planKeyword, file: file, line: line)
            activateAndDismissStickySlashMode(commandKeyword: Constants.grillMeKeyword, file: file, line: line)
            app.demoPause(pacing)
        }

        XCTContext.runActivity(named: "Composer: Send Offline Demo Prompt") { _ in
            focusAndTypePrompt(Constants.tourDemoPrompt, file: file, line: line)
            sendPromptAndVerifyOfflineMockReply(Constants.tourDemoPrompt, file: file, line: line)
            app.demoPause(pacing)
        }
        return self
    }
}

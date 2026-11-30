// ABOUTME: UITests/Suites/ChatAndComposerUITests.swift
// ROLE: Набор UI-тестов для ленты чата, аккордеона шагов, @mention, /plan, /grill-me и офлайн-композера.
// BOUNDARIES: Все взаимодействия выполняются через ChatAndComposerScreen и UITestAccessibilityIDs; без sleep().
// CONTEXT: Покрывает пользовательские сценарии FeatureChat в изолированном демо-профиле без сетевых вызовов.

import Foundation
import XCTest

/// Набор UI-тестов для ленты чата и композера промпта.
final class ChatAndComposerUITests: UITestBase {
    private enum TestData {
        static let seededUserPrompt = "Verify UI Test infrastructure and demo seeding contract."
        static let seededAgentReply = "UI test harness and deterministic EN demo seeding verified."
        static let composerProbePrompt = "1001"
        static let offlineMockPrompt = "2002"
        static let planKeyword = "plan"
        static let grillMeKeyword = "grill"
        static let requestReviewMode = "requestReview"
        static let defaultMode = "defaultMode"
    }

    @MainActor
    func testSeededChatTimelineStepsAccordionAndAnchorRail() {
        app.launch()
        let screen = ChatAndComposerScreen(app: app)

        screen.ensureChatTimelineVisible()

        XCTAssertTrue(
            screen.firstTurnBubble.waitForExistence(timeout: 5.0),
            "В сидированной ленте должен отображаться баббл хода"
        )
        XCTAssertTrue(
            screen.textMatching(TestData.seededUserPrompt).waitForExistence(timeout: 5.0),
            "В ленте должен отображаться сидированный промпт пользователя"
        )
        XCTAssertTrue(
            screen.textMatching(TestData.seededAgentReply).waitForExistence(timeout: 5.0),
            "В ленте должен отображаться сидированный ответ агента"
        )

        screen
            .verifyStepsAccordionToggle()
            .verifyAnchorRailIfVisible()
    }

    @MainActor
    func testPromptComposerControlsPermissionAndContextPopover() {
        app.launch()
        let screen = ChatAndComposerScreen(app: app)

        screen.ensureChatTimelineVisible()

        XCTAssertTrue(
            screen.sendStopButton.waitForExistence(timeout: 5.0),
            "Кнопка отправки должна присутствовать в композере"
        )
        XCTAssertFalse(
            screen.sendStopButton.isEnabled,
            "Кнопка отправки должна быть неактивна при пустом черновике"
        )

        screen
            .inspectAddContextPopover()
            .focusAndTypePrompt(TestData.composerProbePrompt)

        screen.sendStopButton.waitForPredicate("isEnabled == true", timeout: 5.0)

        screen
            .switchPermissionMode(to: TestData.requestReviewMode)
            .switchPermissionMode(to: TestData.defaultMode)
    }

    @MainActor
    func testOfflineDeterministicSendAndMockStreamReply() {
        app.launch()
        let screen = ChatAndComposerScreen(app: app)

        screen
            .ensureChatTimelineVisible()
            .focusAndTypePrompt(TestData.offlineMockPrompt)
            .sendPromptAndVerifyOfflineMockReply(TestData.offlineMockPrompt)

        screen.sendStopButton.waitForPredicate("isEnabled == false", timeout: 5.0)
    }

    @MainActor
    func testSlashAndAtMentionPalettesAndInteractiveModes() {
        app.launch()
        let screen = ChatAndComposerScreen(app: app)

        screen
            .ensureChatTimelineVisible()
            .openAtMentionPaletteAndDismiss()
            .activateAndDismissStickySlashMode(commandKeyword: TestData.planKeyword)
            .activateAndDismissStickySlashMode(commandKeyword: TestData.grillMeKeyword)
            .openSlashPaletteAndSelectFirst()

        screen.sendStopButton.waitForPredicate("isEnabled == true", timeout: 5.0)
    }

    @MainActor
    func testChatAndComposerTourChapter() {
        app.launch()
        let screen = ChatAndComposerScreen(app: app)
        screen.runTourChapter(pacing: demoPacing)
    }
}

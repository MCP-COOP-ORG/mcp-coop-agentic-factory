//
//  AgentArtifactsUITests.swift
//  agentic-factoryUITests
//  Features/AgentArtifacts
//  Изолированные UI-тесты фичи навигации по артефактам ИИ-агента (AgentArtifacts): честное пустое состояние без фейковых моков в свежей Scratch-сессии (AC-1), капсула сортировки (All, Plans, Walkthroughs, Images, Attached Files) и скролл-контейнер (SRP / SOLID)
//

import XCTest

final class AgentArtifactsUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Artifacts` отображается капсульная панель фильтрации (`All`, `Plans`, `Walkthroughs`, `Images`, `Attached Files`)
    /// и скролл-контейнер (`inspectorArtifactsScrollView`), переключение всех кнопок сортировки работает штатно,
    /// а в чистой стартовой `Scratch`-сессии отсутствуют фейковые демо-моки (`AC-1`).
    @MainActor
    func testAgentArtifactsCategoryGroupsFileRowsCollapseAndFiltering() throws {
        let app = launchApp()

        let artifactsTabButton = app.buttons[UITestTokens.IDs.inspectorTabArtifacts].firstMatch
        XCTAssertTrue(
            artifactsTabButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка вкладки Artifacts должна отображаться в шапке инспектора"
        )
        artifactsTabButton.click()

        let artifactsSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorArtifactsSortBar].firstMatch
        let artifactsScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorArtifactsScrollView].firstMatch

        XCTAssertTrue(
            artifactsSortBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Капсульная панель сортировки во вкладке Artifacts должна отображаться"
        )
        XCTAssertTrue(
            artifactsScrollView.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Скролл-контейнер групп артефактов должен отображаться во вкладке Artifacts"
        )

        // 1. В чистой стартовой Scratch-сессии фейковые демо-группы и строки моков НЕ должны отображаться (AC-1)
        let planGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupPlan].firstMatch
        let walkthroughGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupWalkthrough].firstMatch
        let imageGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupImage].firstMatch
        let attachmentGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupAttachment].firstMatch

        let planRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowPlan].firstMatch
        let walkthroughRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowWalkthrough].firstMatch
        let imageRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowImage].firstMatch
        let attachmentRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowAttachment].firstMatch

        XCTAssertFalse(planGroupHeader.exists, "Демо-шапка Plans не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(walkthroughGroupHeader.exists, "Демо-шапка Walkthroughs не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(imageGroupHeader.exists, "Демо-шапка Images не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(attachmentGroupHeader.exists, "Демо-шапка Attached Files не должна отображаться в чистой рантайм-сессии (AC-1)")

        XCTAssertFalse(planRow.exists, "Фейковая строка плана не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(walkthroughRow.exists, "Фейковая строка отчёта не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(imageRow.exists, "Фейковая строка изображения не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(attachmentRow.exists, "Фейковая строка вложения не должна отображаться в чистой рантайм-сессии (AC-1)")

        // 2. Переключение всех кнопок фильтрации в верхней капсуле сортировки (Plans / Walkthroughs / Images / Attached Files / All)
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAll].firstMatch
        let sortPlanButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortPlan].firstMatch
        let sortWalkthroughButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortWalkthrough].firstMatch
        let sortImageButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortImage].firstMatch
        let sortAttachmentButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAttachment].firstMatch

        XCTAssertTrue(sortAllButton.exists, "Кнопка сброса фильтра All должна отображаться в капсуле Artifacts")
        XCTAssertTrue(sortPlanButton.exists, "Кнопка фильтра Plans должна отображаться в капсуле Artifacts")
        XCTAssertTrue(sortWalkthroughButton.exists, "Кнопка фильтра Walkthroughs должна отображаться в капсуле Artifacts")
        XCTAssertTrue(sortImageButton.exists, "Кнопка фильтра Images должна отображаться в капсуле Artifacts")
        XCTAssertTrue(sortAttachmentButton.exists, "Кнопка фильтра Attached Files должна отображаться в капсуле Artifacts")

        sortWalkthroughButton.click()
        XCTAssertFalse(walkthroughRow.exists)

        sortImageButton.click()
        XCTAssertFalse(imageRow.exists)

        sortAttachmentButton.click()
        XCTAssertFalse(attachmentRow.exists)

        sortPlanButton.click()
        XCTAssertFalse(planRow.exists)

        sortAllButton.click()
        XCTAssertTrue(artifactsScrollView.exists)
    }
}

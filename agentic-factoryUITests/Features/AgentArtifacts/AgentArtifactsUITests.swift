//
//  AgentArtifactsUITests.swift
//  agentic-factoryUITests
//  Features/AgentArtifacts
//  Изолированные UI-тесты фичи навигации по артефактам ИИ-агента (AgentArtifacts): раскрытые по умолчанию группы категорий сортировки (Plans, Walkthroughs, Images, Attached Files), строки файлов без левых иконок, сворачивание групп и фильтрация (SRP / SOLID)
//

import XCTest

final class AgentArtifactsUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Artifacts` отображается вертикальный поток групп категорий (`AgentArtifactsView`),
    /// все 4 категории (`Plans`, `Walkthroughs`, `Images`, `Attached Files`) раскрыты по умолчанию,
    /// внутри отображаются строки файлов-артефактов, клик по шапке категории сворачивает/разворачивает её файлы,
    /// а верхняя капсула сортировки фильтрует список по выбранной категории.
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

        // 1. Все 4 категории открыты по умолчанию: проверяем наличие шапок категорий и строк файлов-артефактов
        let planGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupPlan].firstMatch
        let walkthroughGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupWalkthrough].firstMatch
        let imageGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupImage].firstMatch
        let attachmentGroupHeader = app.buttons[UITestTokens.IDs.inspectorArtifactsGroupAttachment].firstMatch

        let planRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowPlan].firstMatch
        let walkthroughRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowWalkthrough].firstMatch
        let imageRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowImage].firstMatch
        let attachmentRow = app.staticTexts[UITestTokens.IDs.inspectorArtifactsRowAttachment].firstMatch

        XCTAssertTrue(planGroupHeader.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(walkthroughGroupHeader.exists)
        XCTAssertTrue(imageGroupHeader.exists)
        XCTAssertTrue(attachmentGroupHeader.exists)

        XCTAssertTrue(planRow.exists, "Строка файла плана (Plans) должна быть видна в открытой по умолчанию группе")
        XCTAssertTrue(walkthroughRow.exists, "Строка файла отчёта (Walkthroughs) должна быть видна в открытой по умолчанию группе")
        XCTAssertTrue(imageRow.exists, "Строка файла изображения (Images) должна быть видна в открытой по умолчанию группе")
        XCTAssertTrue(attachmentRow.exists, "Строка прикреплённого файла (Attached Files) должна быть видна в открытой по умолчанию группе")

        // 2. Сворачивание и разворачивание первой группы (Plans) по клику на её шапку
        planGroupHeader.click()
        XCTAssertFalse(planRow.exists, "После клика по шапке категории Plans вложенные файлы этой группы должны скрываться")
        XCTAssertTrue(walkthroughRow.exists, "Файлы других категорий должны оставаться открытыми")

        planGroupHeader.click()
        XCTAssertTrue(
            planRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Повторный клик по шапке категории Plans должен снова раскрывать её файлы"
        )

        // 3. Фильтрация по категориям в верхней капсуле сортировки (Plans / Walkthroughs / Images / Attached Files / All)
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAll].firstMatch
        let sortPlanButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortPlan].firstMatch
        let sortWalkthroughButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortWalkthrough].firstMatch
        let sortImageButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortImage].firstMatch
        let sortAttachmentButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAttachment].firstMatch

        sortWalkthroughButton.click()
        XCTAssertTrue(walkthroughRow.exists, "При фильтре Walkthroughs должна отображаться строка отчёта")
        XCTAssertFalse(planRow.exists, "При фильтре Walkthroughs файлы других категорий должны скрываться")
        XCTAssertFalse(imageRow.exists)
        XCTAssertFalse(attachmentRow.exists)

        sortImageButton.click()
        XCTAssertTrue(imageRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(planRow.exists)
        XCTAssertFalse(walkthroughRow.exists)

        sortAttachmentButton.click()
        XCTAssertTrue(attachmentRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(imageRow.exists)

        sortPlanButton.click()
        XCTAssertTrue(planRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(attachmentRow.exists)

        sortAllButton.click()
        XCTAssertTrue(planRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(walkthroughRow.exists)
        XCTAssertTrue(imageRow.exists)
        XCTAssertTrue(attachmentRow.exists)
    }
}

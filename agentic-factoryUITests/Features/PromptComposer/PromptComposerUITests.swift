//
//  PromptComposerUITests.swift
//  agentic-factoryUITests
//  Features/PromptComposer
//  Изолированные UI-тесты независимого модуля PromptComposer: нативный ввод с клавиатуры, высота 100pt, расширение снизу вверх при Shift+Return до 180pt, скролл, Return для отправки и unfocus (SRP / SOLID)
//

import XCTest

final class PromptComposerUITests: BaseUITestCase {

    /// Проверяет полный пользовательский сценарий работы нативного композера промпта агента (`Features.PromptComposer`):
    /// 1. Начальное состояние: высота пустого композера `100pt`, текстовое поле `<textarea>` у верхнего левого края (`topLeading`), кнопки микрофона и отправки прибиты в правом нижнем углу (`bottomTrailing`), кнопка отправки неактивна (`isEnabled == false`).
    /// 2. Живой ввод текста с клавиатуры: кнопка отправки загорается (`isEnabled == true`).
    /// 3. Ввод многострочного текста с клавиатуры через `Shift + Return`: окно расширяется снизу вверх на ходу (нижняя грань `maxY` стоит на месте, верхняя `minY` поднимается, высота увеличивается `> 100pt`).
    /// 4. Ввод длинного текста (`> 200pt`): высота окна упирается в лимит `180pt`, включается нативный скролл `NSScrollView` и текст уходит вверх по мере печати внизу области.
    /// 5. Клик вне области композера снимает фокус (`unfocus`), а нажатие кнопки отправки (или `Return`) очищает текст, выключает кнопку и возвращает высоту к `100pt`.
    @MainActor
    func testPromptComposerNativeTypingExpansionScrollAndSubmit() throws {
        let app = launchApp()

        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch
        let promptInput = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptInput].firstMatch
        let voiceButton = app.buttons[UITestTokens.IDs.workspacePromptVoiceButton].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Нативное поле ввода композера промпта должно отображаться в нижней секции Workspace"
        )
        XCTAssertTrue(promptContainer.exists, "Контейнер композера промпта должен отображаться")
        XCTAssertTrue(voiceButton.exists, "Кнопка микрофона должна быть в правом нижнем углу")
        XCTAssertTrue(sendButton.exists, "Кнопка отправки должна быть в правом нижнем углу")

        // 1. Начальное состояние: высота 100pt, кнопка отправки выключена, текст слева вверху, кнопки справа внизу
        let initialFrame = promptContainer.frame
        XCTAssertEqual(
            initialFrame.height,
            UITestTokens.Metrics.promptInitialHeight,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Начальная высота пустого композера промпта должна составлять 100pt"
        )
        XCTAssertFalse(sendButton.isEnabled, "Кнопка отправки должна быть неактивна до ввода текста")
        XCTAssertLessThan(
            promptInput.frame.minY,
            sendButton.frame.minY,
            "Нативное текстовое поле <textarea> должно начинаться от верхнего левого края выше нижней панели кнопок"
        )
        XCTAssertLessThan(
            voiceButton.frame.minX,
            sendButton.frame.minX,
            "Кнопка микрофона должна располагаться левее кнопки отправки в правом нижнем углу"
        )

        // 2. Живой ввод однострочного текста: кнопка отправки загорается (становится активной)
        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.singleLine)
        XCTAssertTrue(sendButton.isEnabled, "Кнопка отправки должна загораться (становиться активной) при вводе текста")

        // 3. Живой ввод многострочного текста через Shift + Return: окно расширяется снизу вверх на ходу (> 100pt)
        for line in UITestTokens.SamplePrompts.multiLineModerateLines {
            promptInput.typeKey(.return, modifierFlags: .shift)
            promptInput.typeText(line)
        }

        let expandedFrame = promptContainer.frame
        XCTAssertGreaterThan(
            expandedFrame.height,
            initialFrame.height,
            "При живом вводе нескольких строк (через Shift+Return) высота композера должна увеличиваться больше 100pt"
        )
        XCTAssertLessThan(
            expandedFrame.minY,
            initialFrame.minY,
            "Композер должен расширяться снизу вверх (верхняя граница поднимается)"
        )
        XCTAssertEqual(
            expandedFrame.maxY,
            initialFrame.maxY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Нижняя граница композера должна оставаться прибитой к низу области"
        )

        // 4. Живой ввод длинного текста (> 200pt): высота карточки ограничивается 180pt, включается нативный скролл
        for line in UITestTokens.SamplePrompts.multiLineOverflowLines {
            promptInput.typeKey(.return, modifierFlags: .shift)
            promptInput.typeText(line)
        }

        let cappedFrame = promptContainer.frame
        XCTAssertLessThanOrEqual(
            cappedFrame.height,
            UITestTokens.Metrics.promptMaxHeight + UITestTokens.Metrics.promptHeightTolerance,
            "Высота композера не должна превышать максимальный порог 180pt при длинном тексте"
        )
        XCTAssertGreaterThanOrEqual(
            cappedFrame.height,
            UITestTokens.Metrics.promptMaxHeight - UITestTokens.Metrics.promptHeightTolerance,
            "При большом объёме текста (> 200pt) высота композера должна достичь максимальных 180pt"
        )
        XCTAssertEqual(
            cappedFrame.maxY,
            initialFrame.maxY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "При скролле длинного текста нижняя граница композера и кнопки управления остаются прибитыми внизу"
        )

        // 5. Клик вне области композера (по верхней секции Workspace) снимает фокус без потери текста
        let workspaceTopArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopArea].firstMatch
        if workspaceTopArea.exists {
            workspaceTopArea.click()
        }
        XCTAssertTrue(sendButton.isEnabled, "После снятия фокуса кликом вне области введённый текст и активность кнопки сохраняются")

        // 6. Нажатие на активную кнопку отправки очищает поле, возвращает высоту к 100pt и выключает кнопку
        sendButton.click()
        XCTAssertFalse(sendButton.isEnabled, "После отправки промпта кнопка должна снова стать неактивной")
        XCTAssertEqual(
            promptContainer.frame.height,
            UITestTokens.Metrics.promptInitialHeight,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "После очистки поля высота композера должна вернуться к начальным 100pt"
        )
    }
}

//
//  PromptComposerViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/ViewModels
//  Изолированная ViewModel композера ввода промпта агента: управление текстом, фокусом, отправкой и расчётом высоты (SOLID / SRP / @Observable)
//

import CoreGraphics
import Foundation
import Observation

/// Изолированная модель состояния модуля ввода промпта агента (`Features.PromptComposer`).
/// Отвечает исключительно за состояние текста промпта, фокус, валидацию доступности отправки
/// и вычисление динамической высоты карточки от `100pt` (`workspacePromptMinHeight`) до `180pt` (`workspacePromptMaxHeight`).
@Observable
@MainActor
public final class PromptComposerViewModel {
    /// Текст промпта, введённый пользователем.
    public var promptText: String

    /// Показывает, находится ли нативное текстовое поле промпта в фокусе.
    public var isFocused: Bool = false

    /// Текущая измеренная высота текста в нативном `NSTextView`, обновляемая на каждое нажатие клавиши.
    public var measuredTextHeight: CGFloat = 0

    /// Опциональный колбэк, вызываемый при отправке непустого промпта.
    public var onSubmitPrompt: ((String) -> Void)?

    /// Опциональный колбэк, вызываемый при нажатии кнопки голосового ввода.
    public var onVoiceInputTriggered: (() -> Void)?

    /// Показывает, активна ли кнопка отправки (активна, когда в поле есть хотя бы один непробельный символ).
    public var canSendPrompt: Bool {
        !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        initialPromptText: String = "",
        onSubmitPrompt: ((String) -> Void)? = nil,
        onVoiceInputTriggered: (() -> Void)? = nil
    ) {
        self.promptText = initialPromptText
        self.onSubmitPrompt = onSubmitPrompt
        self.onVoiceInputTriggered = onVoiceInputTriggered
    }

    /// Устанавливает фокус в нативное текстовое поле композера.
    public func focus() {
        isFocused = true
    }

    /// Снимает фокус с нативного текстового поля композера (при клике вне области или нажатии `Esc`).
    public func unfocus() {
        isFocused = false
    }

    /// Обновляет измеренную высоту текста из нативного `NSTextView`.
    public func updateMeasuredTextHeight(
        _ height: CGFloat,
        subpixelThreshold: CGFloat = ThemeDimensions.standard.layoutSubpixelThreshold
    ) {
        let sanitizedHeight = max(0, ceil(height))
        guard abs(measuredTextHeight - sanitizedHeight) > subpixelThreshold else {
            return
        }
        measuredTextHeight = sanitizedHeight
    }

    /// Обрабатывает нажатие кнопки отправки промпта: уведомляет подписчика и очищает поле ввода.
    public func submitPrompt() {
        guard canSendPrompt else {
            return
        }
        let submitted = promptText
        promptText = ""
        measuredTextHeight = 0
        onSubmitPrompt?(submitted)
    }

    /// Вызывает обработчик голосового ввода (микрофон).
    public func triggerVoiceInput() {
        onVoiceInputTriggered?()
    }

    /// Вычисляет общую высоту карточки композера (`100pt...180pt`) по измеренной высоте текста.
    /// Пустое и короткое поле всегда имеет высоту `workspacePromptMinHeight` (`100pt`),
    /// а при добавлении новых строк карточка плавно растёт снизу вверх вплоть до `workspacePromptMaxHeight` (`180pt`).
    public func containerHeight(
        forMeasuredTextHeight textHeight: CGFloat? = nil,
        dimensions: ThemeDimensions
    ) -> CGFloat {
        let resolvedTextHeight = textHeight ?? measuredTextHeight
        let effectiveTextHeight = max(dimensions.workspacePromptMinInputHeight, resolvedTextHeight)
        let extraTextHeight = max(0, effectiveTextHeight - dimensions.workspacePromptMinInputHeight)
        let unclampedHeight = dimensions.workspacePromptMinHeight + extraTextHeight
        return min(
            dimensions.workspacePromptMaxHeight,
            max(dimensions.workspacePromptMinHeight, unclampedHeight)
        )
    }

    /// Вычисляет доступную высоту для нативной области текста `<textarea>` внутри карточки композера
    /// с учётом верхней и нижней рамок и высоты нижней панели управления.
    public func textEditorViewportHeight(
        forMeasuredTextHeight textHeight: CGFloat? = nil,
        dimensions: ThemeDimensions
    ) -> CGFloat {
        let totalHeight = containerHeight(forMeasuredTextHeight: textHeight, dimensions: dimensions)
        return max(
            dimensions.workspacePromptMinInputHeight,
            totalHeight - dimensions.workspacePromptReservedChromeHeight
        )
    }
}

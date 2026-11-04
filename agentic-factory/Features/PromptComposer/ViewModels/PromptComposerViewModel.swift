//
//  PromptComposerViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/ViewModels
//  Изолированная ViewModel композера ввода промпта агента: управление текстом, голосовым вводом, фокусом, маской скролла, отправкой и расчётом высоты (SOLID / SRP / DIP / @Observable)
//

import CoreGraphics
import Foundation
import Observation

/// Изолированная модель состояния модуля ввода промпта агента (`Features.PromptComposer`).
/// Отвечает исключительно за состояние текста промпта, потоковый голосовой ввод через `SpeechTranscribing`,
/// фокус, состояние градиентной маски скролла (`scrollFadeState`), валидацию доступности отправки
/// и вычисление динамической высоты карточки от `100pt` (`workspacePromptMinHeight`) до `180pt` (`workspacePromptMaxHeight`).
@Observable
@MainActor
public final class PromptComposerViewModel {
    /// Текст промпта, введённый пользователем (с клавиатуры и/или голосом).
    public var promptText: String {
        didSet {
            if promptText != oldValue {
                onPromptTextChanged?(promptText)
            }
        }
    }

    /// Опциональный колбэк, вызываемый при любом изменении черновика текста промпта для сохранения в слепок чата (`AC-3`).
    public var onPromptTextChanged: ((String) -> Void)?

    /// Очередь артефактов и файлов, прикреплённых пользователем к текущему черновику промпта (`+ Add Context` — `AC-5`, `AC-7`).
    public private(set) var pendingAttachments: [AgentArtifactItem] = []

    /// Колбэк запроса на прикрепление контекста через системное диалоговое окно (`Files` / `Images`).
    @ObservationIgnored public var onRequestAddContext: ((PromptContextAttachmentMode) -> Void)?

    /// Колбэк удаления вложения из черновика промпта пользователем (для очистки из сессионного карантина).
    @ObservationIgnored public var onRemoveAttachment: ((AgentArtifactItem) -> Void)?

    /// Показывает, находится ли нативное текстовое поле промпта в фокусе.
    public var isFocused: Bool = false

    /// Текущая измеренная высота текста в нативном `NSTextView`, обновляемая на каждое нажатие клавиши или голосовой сегмент.
    public var measuredTextHeight: CGFloat = 0

    /// Состояние верхней и нижней градиентных масок скролла внутри текстового поля промпта (`ScrollEdgeFadeState`).
    public private(set) var scrollFadeState: ScrollEdgeFadeState = .hidden

    /// Доменное состояние голосового ввода (`.idle`, `.recording`, `.failed`).
    public private(set) var voiceRecordingState: VoiceRecordingState = .idle

    /// Показывает, идёт ли в данный момент потоковая генерация ответа модели (блокирует повторную отправку — `AC-8`).
    public var isGeneratingResponse: Bool = false

    /// Опциональный колбэк, вызываемый при отправке непустого промпта или промпта с вложениями.
    public var onSubmitPrompt: ((String) -> Void)?

    /// Опциональный колбэк, вызываемый при нажатии кнопки голосового ввода.
    public var onVoiceInputTriggered: (() -> Void)?

    /// Показывает, активна ли кнопка отправки (активна, когда в поле есть непробельный символ или прикреплено вложение, и не идёт генерация ответа).
    public var canSendPrompt: Bool {
        (promptText.trimmedNonEmpty != nil || !pendingAttachments.isEmpty) && !isGeneratingResponse
    }

    private let speechTranscriber: any SpeechTranscribing
    private let localeProvider: @MainActor () -> Locale
    private let contextualStrings: [String]
    private var voiceStreamingTask: Task<Void, Never>?
    private var transcriptAccumulator: PromptSpeechTranscriptAccumulator?

    public init(
        initialPromptText: String = "",
        speechTranscriber: (any SpeechTranscribing)? = nil,
        localeProvider: (@MainActor () -> Locale)? = nil,
        contextualStrings: [String] = PromptSpeechDomainVocabulary.defaultContextualStrings,
        onSubmitPrompt: ((String) -> Void)? = nil,
        onVoiceInputTriggered: (() -> Void)? = nil
    ) {
        self.promptText = initialPromptText
        self.speechTranscriber = speechTranscriber ?? SpeechAnalyzerService.shared
        self.localeProvider = localeProvider ?? {
            if let primarySystemLanguage = Locale.preferredLanguages.first {
                return Locale(identifier: primarySystemLanguage)
            }
            return .autoupdatingCurrent
        }
        self.contextualStrings = contextualStrings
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
        subpixelThreshold: CGFloat? = nil
    ) {
        let resolvedThreshold = subpixelThreshold ?? ThemeDimensions.standard.layoutSubpixelThreshold
        let sanitizedHeight = max(0, ceil(height))
        guard abs(measuredTextHeight - sanitizedHeight) > resolvedThreshold else {
            return
        }
        measuredTextHeight = sanitizedHeight
    }

    /// Обновляет состояние верхней и нижней градиентных масок при вертикальном скролле в `<textarea>`.
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        if scrollFadeState != newState {
            scrollFadeState = newState
        }
    }

    /// Обрабатывает нажатие кнопки отправки промпта: автоматически завершает запись голоса, уведомляет подписчика и очищает поле ввода и очередь вложений.
    public func submitPrompt() {
        guard canSendPrompt else {
            return
        }
        if voiceRecordingState.isActive {
            stopVoiceRecording()
        }
        let submitted = promptText.trimmedNonEmpty ?? ""
        promptText = ""
        measuredTextHeight = 0
        scrollFadeState = .hidden
        onSubmitPrompt?(submitted)
        clearPendingAttachments()
    }

    // MARK: - Управление контекстными вложениями (+ Add Context — AC-5, AC-7)

    /// Запрашивает у координатора выбор файлов контекста в указанном режиме (`Files` / `Images`).
    public func requestAddContext(_ mode: PromptContextAttachmentMode) {
        onRequestAddContext?(mode)
    }

    /// Добавляет провалидированные артефакты в очередь вложений текущего промпта без дубликатов по `runtimeIdentityKey`.
    public func appendPendingAttachments(_ items: [AgentArtifactItem]) {
        guard !items.isEmpty else { return }
        for item in items {
            if let existingIndex = pendingAttachments.firstIndex(where: { $0.runtimeIdentityKey == item.runtimeIdentityKey }) {
                pendingAttachments[existingIndex] = pendingAttachments[existingIndex].mergingRuntimeState(from: item)
            } else {
                pendingAttachments.append(item)
            }
        }
    }

    /// Удаляет вложение из очереди перед отправкой промпта и уведомляет координатор для очистки карантина.
    public func removePendingAttachment(id: UUID) {
        guard let index = pendingAttachments.firstIndex(where: { $0.id == id }) else { return }
        let removed = pendingAttachments.remove(at: index)
        onRemoveAttachment?(removed)
    }

    /// Очищает очередь вложений в композере после отправки промпта (сами артефакты остаются в сессии).
    public func clearPendingAttachments() {
        pendingAttachments.removeAll()
    }

    /// Переключает состояние голосового ввода: запускает/останавливает запись или открывает Системные настройки при запрете микрофона.
    public func triggerVoiceInput() {
        onVoiceInputTriggered?()

        switch voiceRecordingState {
        case .recording:
            stopVoiceRecording()
        case .failed(.microphonePermissionDenied):
            speechTranscriber.openMicrophonePrivacySettings()
            voiceRecordingState = .idle
        case .idle, .failed:
            startVoiceRecording()
        }
    }

    /// Запускает потоковое распознавание речи и склеивает результаты с текущим текстом промпта.
    public func startVoiceRecording() {
        voiceStreamingTask?.cancel()
        transcriptAccumulator = PromptSpeechTranscriptAccumulator(baseText: promptText)
        voiceRecordingState = .recording
        isFocused = true

        let preferredLocale = localeProvider()
        let domainTerms = contextualStrings
        let stream = speechTranscriber.startTranscribing(
            preferredLocale: preferredLocale,
            contextualStrings: domainTerms
        )

        voiceStreamingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                for try await segment in stream {
                    if Task.isCancelled { break }
                    guard var accumulator = self.transcriptAccumulator else { break }
                    self.promptText = accumulator.apply(segment)
                    self.transcriptAccumulator = accumulator
                }
                if !Task.isCancelled && self.voiceRecordingState.isActive {
                    self.voiceRecordingState = .idle
                    self.transcriptAccumulator = nil
                }
            } catch is CancellationError {
                if self.voiceRecordingState.isActive {
                    self.voiceRecordingState = .idle
                }
                self.transcriptAccumulator = nil
            } catch let reason as VoiceInputFailureReason {
                self.voiceRecordingState = .failed(reason)
                self.transcriptAccumulator = nil
            } catch {
                self.voiceRecordingState = .failed(.audioCaptureFailed)
                self.transcriptAccumulator = nil
            }
        }
    }

    /// Принудительно останавливает активную запись голоса и фиксирует надиктованный текст.
    public func stopVoiceRecording() {
        voiceStreamingTask?.cancel()
        voiceStreamingTask = nil
        transcriptAccumulator = nil
        if voiceRecordingState.isActive {
            voiceRecordingState = .idle
        }
        let transcriber = speechTranscriber
        Task { @MainActor in
            await transcriber.stopTranscribing()
        }
    }

    /// Вычисляет общую высоту карточки композера (`100pt...180pt`) по измеренной высоте текста.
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

    /// Вычисляет доступную высоту для нативной области текста `<textarea>` внутри карточки композера.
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

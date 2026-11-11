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
    private struct DismissedSlashState: Equatable {
        let slashUTF16Location: Int
        let query: String
    }

    /// Текст промпта, введённый пользователем (с клавиатуры и/или голосом).
    public var promptText: String {
        didSet {
            if preserveCaretOnNextTextSet {
                preserveCaretOnNextTextSet = false
            } else if promptText != oldValue {
                caretUTF16Offset = nil
            }
            if promptText != oldValue {
                onPromptTextChanged?(promptText)
                handlePromptTextChangeForSlashPalette(oldValue: oldValue)
            }
        }
    }

    /// Текущая позиция каретки в UTF-16 кодовых единицах `NSTextView` (`nil` означает конец строки).
    public private(set) var caretUTF16Offset: Int? = nil

    @ObservationIgnored private var preserveCaretOnNextTextSet: Bool = false

    /// Опциональный колбэк, вызываемый при любом изменении черновика текста промпта для сохранения в слепок чата (`AC-3`).
    @ObservationIgnored public var onPromptTextChanged: ((String) -> Void)?

    /// Доступные в текущей рабочей области Slash-команды (`SystemHarness` [SYS] + активные `SKILL.md` [SKILL] — `AC-1..AC-3`).
    public var availableSlashCommands: [SlashCommandDescriptor] = [] {
        didSet {
            clampSlashSelectionIndex()
        }
    }

    /// Персистентное состояние активного липкого режима (`Sticky Read-Only`), удерживаемого для текущей сессии (`AC-5`).
    public var activeStickySlashMode: SessionStickySlashMode? = nil

    /// Опциональный колбэк снятия активного липкого режима пользователем (`×`).
    @ObservationIgnored public var onDismissStickySlashMode: (() -> Void)?

    /// Индекс выбранного элемента в палитре автодополнения `/`.
    public private(set) var selectedSlashCommandIndex: Int = 0

    /// Запомненная позиция и запрос токена `/`, для которого палитра была явно скрыта клавишей Esc.
    private var dismissedSlashState: DismissedSlashState? = nil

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
    @ObservationIgnored public var onSubmitPrompt: ((String) -> Void)?

    /// Опциональный колбэк, вызываемый при нажатии кнопки мгновенной остановки генерации (`Stop` — `AC-3`).
    @ObservationIgnored public var onStopRequested: (() -> Void)?

    /// Опциональный колбэк, вызываемый при нажатии кнопки голосового ввода.
    @ObservationIgnored public var onVoiceInputTriggered: (() -> Void)?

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
        caretUTF16Offset = nil
        measuredTextHeight = 0
        scrollFadeState = .hidden
        dismissedSlashState = nil
        selectedSlashCommandIndex = 0
        onSubmitPrompt?(submitted)
        clearPendingAttachments()
    }

    /// Запрашивает мгновенную остановку активной генерации `[MA]` и всех запущенных им субагентов (`AC-3`).
    public func requestStop() {
        guard isGeneratingResponse else {
            return
        }
        onStopRequested?()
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
            pendingAttachments.upsertRuntimeItem(item)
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

    // MARK: - Подсистема палитры Slash-команд и липкого режима (AC-3, AC-5)

    /// Синхронизирует текущую позицию каретки из нативного `NSTextView` (при вводе символов и перемещении курсора).
    public func updateCaretUTF16Offset(_ offset: Int?, forUpcomingTextChange: Bool = false) {
        preserveCaretOnNextTextSet = forUpcomingTextChange
        guard caretUTF16Offset != offset else {
            return
        }
        caretUTF16Offset = offset
        if !forUpcomingTextChange {
            handlePromptTextChangeForSlashPalette(oldValue: promptText)
        }
    }

    /// Текущий распознанный токен `/запрос` относительно позиции курсора (в начале текста или после пробела/переноса строки).
    public var activeSlashAutocompleteMatch: ActiveSlashAutocompleteMatch? {
        SlashCommandTokens.activeAutocompleteMatch(
            in: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
    }

    /// Извлекает активный поисковый запрос команды после слэша относительно текущей позиции курсора.
    public var activeSlashQuery: String? {
        activeSlashAutocompleteMatch?.query
    }

    /// Список Slash-команд, отфильтрованных по текущему запросу (совпадения по началу slug идут первыми).
    public var filteredSlashCommands: [SlashCommandDescriptor] {
        guard let rawQuery = activeSlashQuery else {
            return []
        }
        let query = rawQuery.trimmingCharacters(in: .whitespaces).lowercased()
        if query.isEmpty {
            return availableSlashCommands
        }
        var prefixMatches: [SlashCommandDescriptor] = []
        var otherMatches: [SlashCommandDescriptor] = []

        for command in availableSlashCommands {
            let slugLower = command.slug.lowercased()
            let titleLower = command.title.lowercased()

            if slugLower.hasPrefix(query) {
                prefixMatches.append(command)
            } else if slugLower.contains(query) || titleLower.contains(query) {
                otherMatches.append(command)
            }
        }
        return prefixMatches + otherMatches
    }

    /// Показывает, должна ли всплывающая палитра Slash-команд отображаться в текущий момент.
    public var isSlashPalettePresented: Bool {
        guard let match = activeSlashAutocompleteMatch else {
            return false
        }
        guard !filteredSlashCommands.isEmpty else {
            return false
        }
        let candidateState = DismissedSlashState(
            slashUTF16Location: match.slashUTF16Location,
            query: match.query
        )
        if dismissedSlashState == candidateState {
            return false
        }
        return true
    }

    /// Перемещает курсор выбора в палитре вверх (с циклическим переходом).
    public func moveSlashSelectionUp() {
        let count = filteredSlashCommands.count
        guard count > 0 else { return }
        selectedSlashCommandIndex = (selectedSlashCommandIndex - 1 + count) % count
    }

    /// Перемещает курсор выбора в палитре вниз (с циклическим переходом).
    public func moveSlashSelectionDown() {
        let count = filteredSlashCommands.count
        guard count > 0 else { return }
        selectedSlashCommandIndex = (selectedSlashCommandIndex + 1) % count
    }

    /// Скрывает палитру для текущего токена ввода при нажатии Esc без потери фокуса ввода.
    public func dismissSlashPalette() {
        if let match = activeSlashAutocompleteMatch {
            dismissedSlashState = DismissedSlashState(
                slashUTF16Location: match.slashUTF16Location,
                query: match.query
            )
        }
    }

    /// Подтверждает выбранную в данный момент команду в палитре.
    @discardableResult
    public func confirmSelectedSlashCommand() -> Bool {
        guard isSlashPalettePresented else {
            return false
        }
        let commands = filteredSlashCommands
        guard commands.indices.contains(selectedSlashCommandIndex) else {
            return false
        }
        let command = commands[selectedSlashCommandIndex]
        selectSlashCommand(command)
        return true
    }

    /// Подставляет команду на место активного `/запроса` с пробелом и переносит курсор за вставленный токен, сохраняя весь остальной текст промпта.
    public func selectSlashCommand(_ command: SlashCommandDescriptor) {
        if let match = activeSlashAutocompleteMatch {
            let hasTrailingSpaceAlready = match.tokenRange.upperBound < promptText.endIndex
                && promptText[match.tokenRange.upperBound] == SlashCommandTokens.spaceCharacter
            let replacement = hasTrailingSpaceAlready
                ? command.displayCommand
                : "\(command.displayCommand)\(SlashCommandTokens.spaceSeparator)"

            var updatedPrompt = promptText
            updatedPrompt.replaceSubrange(match.tokenRange, with: replacement)

            let targetCaretOffset = hasTrailingSpaceAlready
                ? match.slashUTF16Location + replacement.utf16.count + SlashCommandTokens.spaceSeparator.utf16.count
                : match.slashUTF16Location + replacement.utf16.count

            dismissedSlashState = nil
            selectedSlashCommandIndex = 0
            caretUTF16Offset = targetCaretOffset
            preserveCaretOnNextTextSet = true
            promptText = updatedPrompt
        } else {
            let fallbackText = "\(command.displayCommand)\(SlashCommandTokens.spaceSeparator)"
            dismissedSlashState = nil
            selectedSlashCommandIndex = 0
            caretUTF16Offset = fallbackText.utf16.count
            preserveCaretOnNextTextSet = true
            promptText = fallbackText
        }
    }

    /// Снимает активный липкий режим Read-Only и уведомляет внешнего подписчика.
    public func dismissStickySlashMode() {
        activeStickySlashMode = nil
        onDismissStickySlashMode?()
    }

    private func handlePromptTextChangeForSlashPalette(oldValue: String) {
        if let match = activeSlashAutocompleteMatch {
            let currentState = DismissedSlashState(
                slashUTF16Location: match.slashUTF16Location,
                query: match.query
            )
            if currentState != dismissedSlashState {
                dismissedSlashState = nil
            }
        } else {
            dismissedSlashState = nil
        }
        clampSlashSelectionIndex()
    }

    private func clampSlashSelectionIndex() {
        let count = filteredSlashCommands.count
        if count == 0 {
            selectedSlashCommandIndex = 0
        } else if selectedSlashCommandIndex >= count {
            selectedSlashCommandIndex = max(0, count - 1)
        }
    }
}

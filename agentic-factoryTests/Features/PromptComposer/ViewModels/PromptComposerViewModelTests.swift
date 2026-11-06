//
//  PromptComposerViewModelTests.swift
//  agentic-factoryTests
//  Features/PromptComposer/ViewModels
//  Изолированные модульные тесты PromptComposerViewModel и доменных моделей голосового ввода: склейка транскрипции, билингвальное слияние RU + EN, состояния записи, отказ микрофона и высота 100pt...220pt (SRP / SOLID / DIP)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Тестовый стаб сервиса распознавания речи (`SpeechTranscribing`) для детерминированного тестирования без обращения к аппаратному микрофону.
@MainActor
private final class MockSpeechTranscriber: SpeechTranscribing {
    var segmentsToYield: [SpeechTranscriptionSegment] = []
    var failureToThrow: VoiceInputFailureReason?
    var keepStreamOpen: Bool = false
    private(set) var startCallCount: Int = 0
    private(set) var stopCallCount: Int = 0
    private(set) var openPrivacySettingsCallCount: Int = 0
    private(set) var lastPreferredLocale: Locale?
    private(set) var lastContextualStrings: [String] = []

    func startTranscribing(
        preferredLocale: Locale,
        contextualStrings: [String]
    ) -> AsyncThrowingStream<SpeechTranscriptionSegment, any Error> {
        startCallCount += 1
        lastPreferredLocale = preferredLocale
        lastContextualStrings = contextualStrings
        let segments = segmentsToYield
        let failure = failureToThrow
        let keepOpen = keepStreamOpen

        return AsyncThrowingStream { continuation in
            if let failure {
                continuation.finish(throwing: failure)
                return
            }
            for segment in segments {
                continuation.yield(segment)
            }
            if !keepOpen {
                continuation.finish()
            }
        }
    }

    func stopTranscribing() async {
        stopCallCount += 1
    }

    func openMicrophonePrivacySettings() {
        openPrivacySettingsCallCount += 1
    }
}

@Suite("Тестирование PromptComposerViewModel и доменного голосового ввода (Features.PromptComposer)", .serialized)
@MainActor
struct PromptComposerViewModelTests {
    private static let sampleAttachmentSchemaFileName = "schema.json"
    private static let sampleAttachmentSchemaPathV1 = "/tmp/schema.json"
    private static let sampleAttachmentSchemaPathV2 = "/tmp/schema_v2.json"
    private static let sampleAttachmentSchemaBytesV1 = 42
    private static let sampleAttachmentSchemaBytesV2 = 84
    private static let sampleAttachmentImageFileName = "mockup.png"
    private static let sampleAttachmentImagePath = "/tmp/mockup.png"
    private static let sampleAttachmentImageBytes = 1024
    private static let expectedTwoAttachmentsCount = 2
    private static let expectedMinContainerHeight: CGFloat = 100
    private static let expectedMaxContainerHeight: CGFloat = 220
    private static let expectedMinInputHeight: CGFloat = 52
    private static let zeroMeasuredTextHeight: CGFloat = 0
    private static let singleLineMeasuredTextHeight: CGFloat = 18
    private static let mediumMeasuredTextHeight: CGFloat = 88
    private static let expectedExpandedContainerHeight: CGFloat = 136
    private static let overflowingMeasuredTextHeight: CGFloat = 240

    @Test("Композер промпта по умолчанию пуст, не в фокусе, а кнопка отправки неактивна для пустой и пробельной строки")
    func promptComposerInitialAndWhitespaceValidation() {
        let mockTranscriber = MockSpeechTranscriber()
        let viewModel = PromptComposerViewModel(speechTranscriber: mockTranscriber)
        #expect(viewModel.promptText.isEmpty)
        #expect(!viewModel.canSendPrompt)
        #expect(!viewModel.isFocused)
        #expect(viewModel.voiceRecordingState == .idle)

        viewModel.promptText = "   \n\t  "
        #expect(!viewModel.canSendPrompt)

        viewModel.promptText = "Create agent pipeline"
        #expect(viewModel.canSendPrompt)
    }

    @Test("Отправка промпта передаёт введённый текст в колбэк, очищает поле ввода, сбрасывает высоту и деактивирует кнопку")
    func submitPromptClearsInputAndNotifiesCallback() {
        let mockTranscriber = MockSpeechTranscriber()
        var submittedTexts: [String] = []
        var voiceTriggeredCount = 0

        let viewModel = PromptComposerViewModel(
            initialPromptText: "Run harness verification",
            speechTranscriber: mockTranscriber,
            onSubmitPrompt: { text in
                submittedTexts.append(text)
            },
            onVoiceInputTriggered: {
                voiceTriggeredCount += 1
            }
        )
        viewModel.updateMeasuredTextHeight(76)

        #expect(viewModel.canSendPrompt)
        viewModel.submitPrompt()

        #expect(submittedTexts == ["Run harness verification"])
        #expect(viewModel.promptText.isEmpty)
        #expect(viewModel.measuredTextHeight == 0)
        #expect(!viewModel.canSendPrompt)

        // Повторная отправка при пустом поле ничего не делает
        viewModel.submitPrompt()
        #expect(submittedTexts.count == 1)

        // Проверка триггера голосового ввода
        viewModel.triggerVoiceInput()
        #expect(voiceTriggeredCount == 1)
        #expect(mockTranscriber.startCallCount == 1)
    }

    @Test("Доменный аккумулятор PromptSpeechTranscriptAccumulator корректно склеивает Base + Finalized + Volatile без лишних пробелов")
    func domainTranscriptAccumulatorComposesBaseFinalizedAndVolatile() {
        var accumulator = PromptSpeechTranscriptAccumulator(baseText: "Inspect @WorkspaceView")
        #expect(accumulator.composedPromptText == "Inspect @WorkspaceView")

        // Промежуточная гипотеза (isFinal == false)
        let volatile1 = accumulator.apply(SpeechTranscriptionSegment(text: "and check", isFinal: false))
        #expect(volatile1 == "Inspect @WorkspaceView and check")

        // Уточнённая промежуточная гипотеза заменяет предыдущий volatile-хвост
        let volatile2 = accumulator.apply(SpeechTranscriptionSegment(text: "and check logs", isFinal: false))
        #expect(volatile2 == "Inspect @WorkspaceView and check logs")

        // Фиксация фразы (isFinal == true) переносит её в finalizedTranscript и очищает volatile
        let finalized1 = accumulator.apply(SpeechTranscriptionSegment(text: "and check logs.", isFinal: true))
        #expect(finalized1 == "Inspect @WorkspaceView and check logs.")
        #expect(accumulator.volatileTranscript.isEmpty)

        // Следующая фраза в той же сессии записи дописывается следом
        let volatile3 = accumulator.apply(SpeechTranscriptionSegment(text: "Then run build", isFinal: false))
        #expect(volatile3 == "Inspect @WorkspaceView and check logs. Then run build")
    }

    @Test("Билингвальный алгоритм BilingualTranscriptMerger сохраняет русскую речь с цифрами и подставляет английские слова на участках высокой уверенности")
    func bilingualTranscriptMergerCombinesRussianNumbersAndEnglish() {
        let primaryRussianRuns = [
            TimedTranscriptionRun(text: "1 2 3 4 5 ", confidence: 0.95, startTimeSeconds: 0.0, endTimeSeconds: 1.6),
            TimedTranscriptionRun(text: "ты распознаешь слова ", confidence: 0.93, startTimeSeconds: 1.7, endTimeSeconds: 4.1),
            TimedTranscriptionRun(text: "я Соня", confidence: 0.55, startTimeSeconds: 4.2, endTimeSeconds: 5.0)
        ]
        let secondaryEnglishRuns = [
            TimedTranscriptionRun(text: "I didn't want ", confidence: 0.12, startTimeSeconds: 0.0, endTimeSeconds: 1.6),
            TimedTranscriptionRun(text: "to emoji ", confidence: 0.09, startTimeSeconds: 1.7, endTimeSeconds: 4.1),
            TimedTranscriptionRun(text: "yes ", confidence: 0.80, startTimeSeconds: 4.2, endTimeSeconds: 4.5),
            TimedTranscriptionRun(text: "or not", confidence: 0.82, startTimeSeconds: 4.5, endTimeSeconds: 5.0)
        ]

        let merged = BilingualTranscriptMerger.merge(
            primary: primaryRussianRuns,
            secondary: secondaryEnglishRuns
        )
        #expect(merged == "1 2 3 4 5 ты распознаешь слова yes or not")
    }

    @Test("Потоковый голосовой ввод в реальном времени дописывает текст в поле и останавливается при повторном нажатии или отправке")
    func voiceStreamingAppendsToPromptAndStopsOnToggleOrSubmit() async throws {
        let mockTranscriber = MockSpeechTranscriber()
        mockTranscriber.keepStreamOpen = true
        mockTranscriber.segmentsToYield = [
            SpeechTranscriptionSegment(text: "Configure", isFinal: false),
            SpeechTranscriptionSegment(text: "Configure MCP pipeline", isFinal: true)
        ]

        let viewModel = PromptComposerViewModel(
            initialPromptText: "Please",
            speechTranscriber: mockTranscriber
        )

        viewModel.triggerVoiceInput()
        #expect(viewModel.voiceRecordingState == .recording)
        #expect(viewModel.isFocused)

        try await Task.sleep(for: .milliseconds(25))

        #expect(viewModel.promptText == "Please Configure MCP pipeline")
        #expect(mockTranscriber.lastContextualStrings == PromptSpeechDomainVocabulary.defaultContextualStrings)

        // Повторное нажатие останавливает активную запись
        viewModel.triggerVoiceInput()
        #expect(viewModel.voiceRecordingState == .idle)
    }

    @Test("При запрете доступа к микрофону состояние переходит в microphonePermissionDenied, а повторный клик открывает Системные настройки")
    func microphonePermissionDeniedTransitionsAndOpensSystemSettings() async throws {
        let mockTranscriber = MockSpeechTranscriber()
        mockTranscriber.failureToThrow = .microphonePermissionDenied

        let viewModel = PromptComposerViewModel(speechTranscriber: mockTranscriber)
        viewModel.triggerVoiceInput()

        try await Task.sleep(for: .milliseconds(25))

        #expect(viewModel.voiceRecordingState == .failed(.microphonePermissionDenied))
        #expect(viewModel.voiceRecordingState.isPermissionDenied)

        // Повторный клик по кнопке в состоянии отказа открывает настройки конфиденциальности macOS и сбрасывает статус
        viewModel.triggerVoiceInput()
        #expect(mockTranscriber.openPrivacySettingsCallCount == 1)
        #expect(viewModel.voiceRecordingState == .idle)
    }

    @Test("Методы focus и unfocus корректно переключают состояние фокуса композера промпта")
    func promptFocusAndUnfocusTransitions() {
        let mockTranscriber = MockSpeechTranscriber()
        let viewModel = PromptComposerViewModel(speechTranscriber: mockTranscriber)
        #expect(!viewModel.isFocused)

        viewModel.focus()
        #expect(viewModel.isFocused)

        viewModel.unfocus()
        #expect(!viewModel.isFocused)
    }

    @Test("Высота карточки композера начинается со 100pt, растёт по мере добавления строк и ограничивается максимумом 220pt")
    func containerHeightStartsAtOneHundredAndCapsAtTwoHundredTwenty() {
        let mockTranscriber = MockSpeechTranscriber()
        let viewModel = PromptComposerViewModel(speechTranscriber: mockTranscriber)
        let dimensions = WarmGraphiteTheme().dimensions

        #expect(dimensions.workspacePromptMinHeight == Self.expectedMinContainerHeight)
        #expect(dimensions.workspacePromptMaxHeight == Self.expectedMaxContainerHeight)
        #expect(dimensions.workspacePromptMinInputHeight == Self.expectedMinInputHeight)

        #expect(viewModel.containerHeight(forMeasuredTextHeight: Self.zeroMeasuredTextHeight, dimensions: dimensions) == Self.expectedMinContainerHeight)
        #expect(viewModel.containerHeight(forMeasuredTextHeight: Self.singleLineMeasuredTextHeight, dimensions: dimensions) == Self.expectedMinContainerHeight)
        #expect(viewModel.containerHeight(forMeasuredTextHeight: Self.expectedMinInputHeight, dimensions: dimensions) == Self.expectedMinContainerHeight)

        let expandedHeight = viewModel.containerHeight(forMeasuredTextHeight: Self.mediumMeasuredTextHeight, dimensions: dimensions)
        #expect(expandedHeight == Self.expectedExpandedContainerHeight)
        #expect(expandedHeight > dimensions.workspacePromptMinHeight)
        #expect(expandedHeight < dimensions.workspacePromptMaxHeight)

        let cappedHeight = viewModel.containerHeight(forMeasuredTextHeight: Self.overflowingMeasuredTextHeight, dimensions: dimensions)
        #expect(cappedHeight == dimensions.workspacePromptMaxHeight)
        #expect(cappedHeight == Self.expectedMaxContainerHeight)
    }

    @Test("Локализованные строки и дизайн-токены композера промпта и голосового ввода валидны")
    func promptComposerStringsAndDesignTokensAreValid() {
        let dimensions = WarmGraphiteTheme().dimensions
        #expect(!AppStrings.workspacePromptPlaceholder.isEmpty)
        #expect(!AppStrings.workspacePromptVoiceTooltip.isEmpty)
        #expect(!AppStrings.workspacePromptVoiceStopTooltip.isEmpty)
        #expect(!AppStrings.workspacePromptVoicePermissionDeniedTooltip.isEmpty)
        #expect(!AppStrings.workspacePromptSendTooltip.isEmpty)
        #expect(!AppSymbols.promptVoiceInput.isEmpty)
        #expect(!AppSymbols.promptVoiceRecording.isEmpty)
        #expect(!AppSymbols.promptVoicePermissionDenied.isEmpty)
        #expect(!AppSymbols.promptSend.isEmpty)
        #expect(!AppSystemURLs.microphonePrivacySettings.isEmpty)
        #expect(dimensions.workspacePromptMinHeight == Self.expectedMinContainerHeight)
        #expect(dimensions.workspacePromptMaxHeight == Self.expectedMaxContainerHeight)
        #expect(dimensions.workspacePromptMinInputHeight == Self.expectedMinInputHeight)
        #expect(dimensions.workspacePromptSendButtonSize > Self.zeroMeasuredTextHeight)
    }

    @Test("AC-5 & AC-6: Управление контекстными вложениями (+ Add Context), дедупликация чипов, удаление до отправки и очистка чипов после отправки")
    func pendingAttachmentsLifecycleDeduplicationAndSubmission() {
        let mockTranscriber = MockSpeechTranscriber()
        var requestedModes: [PromptContextAttachmentMode] = []
        var removedAttachments: [AgentArtifactItem] = []
        var capturedAttachmentsOnSubmit: [AgentArtifactItem] = []

        let viewModel = PromptComposerViewModel(speechTranscriber: mockTranscriber)
        viewModel.onRequestAddContext = { mode in
            requestedModes.append(mode)
        }
        viewModel.onRemoveAttachment = { item in
            removedAttachments.append(item)
        }
        viewModel.onSubmitPrompt = { [weak viewModel] _ in
            capturedAttachmentsOnSubmit = viewModel?.pendingAttachments ?? []
        }

        // 1. Запрос открытия системного пикера для Files и Images
        viewModel.requestAddContext(.files)
        viewModel.requestAddContext(.images)
        #expect(requestedModes == [.files, .images])

        // 2. Добавление вложений включает кнопку отправки даже при пустом текстовом поле
        let schemaItem = AgentArtifactItem(
            fileName: Self.sampleAttachmentSchemaFileName,
            kind: .attachment,
            artifactFilePath: Self.sampleAttachmentSchemaPathV1,
            byteCount: Self.sampleAttachmentSchemaBytesV1
        )
        let imageItem = AgentArtifactItem(
            fileName: Self.sampleAttachmentImageFileName,
            kind: .image,
            artifactFilePath: Self.sampleAttachmentImagePath,
            byteCount: Self.sampleAttachmentImageBytes
        )
        viewModel.appendPendingAttachments([schemaItem, imageItem])
        #expect(viewModel.pendingAttachments.count == Self.expectedTwoAttachmentsCount)
        #expect(viewModel.canSendPrompt)

        // 3. Повторное добавление того же файла обновляет метаданные на месте с сохранением UUID
        let updatedSchema = AgentArtifactItem(
            fileName: Self.sampleAttachmentSchemaFileName,
            kind: .attachment,
            artifactFilePath: Self.sampleAttachmentSchemaPathV2,
            byteCount: Self.sampleAttachmentSchemaBytesV2
        )
        viewModel.appendPendingAttachments([updatedSchema])
        #expect(viewModel.pendingAttachments.count == Self.expectedTwoAttachmentsCount)
        #expect(viewModel.pendingAttachments.first?.id == schemaItem.id)
        #expect(viewModel.pendingAttachments.first?.byteCount == Self.sampleAttachmentSchemaBytesV2)

        // 4. Удаление чипа (×) до отправки вызывает onRemoveAttachment для очистки карантина
        viewModel.removePendingAttachment(id: schemaItem.id)
        #expect(viewModel.pendingAttachments.map(\.id) == [imageItem.id])
        #expect(removedAttachments.map(\.id) == [schemaItem.id])

        // 5. Отправка промпта передаёт активные вложения подписчику и очищает ленту чипов в композере
        viewModel.submitPrompt()
        #expect(capturedAttachmentsOnSubmit.map(\.id) == [imageItem.id])
        #expect(viewModel.pendingAttachments.isEmpty)
        #expect(!viewModel.canSendPrompt)
    }
}

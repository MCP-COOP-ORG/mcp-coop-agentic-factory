//
//  AgentOutputViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/ViewModels
//  Изолированная ViewModel безрамочной области вывода текста диалога агента: интерактивный таймлайн, телеметрия шагов, аккордеоны и откат чекпоинтов (AC-1..AC-9 / SOLID / SRP / DRY / @Observable)
//

import CoreGraphics
import Foundation
import Observation

/// Изолированная модель состояния безрамочной области вывода текста диалога (`Features.AgentOutput`).
/// Располагается между верхней секцией `Workspace` и нижним `PromptComposerView`.
/// Отвечает за:
/// 1. Хранение и обновление упорядоченного потока сообщений диалога (`messages: [ConversationMessage]`).
/// 2. Интерактивные состояния бабблов пользователя, групп `Worked for Xs` и строк-аккордеонов процессов.
/// 3. Пошаговую потоковую телеметрию кодинг-инструментов и внешних хуков.
/// 4. Подтверждение и исполнение отката диалога к чекпоинту (`Confirm Undo`).
/// 5. Управление градиентной маской вертикального скролла (`scrollFadeState: ScrollEdgeFadeState`).
@Observable
@MainActor
public final class AgentOutputViewModel {
    /// Упорядоченный поток сообщений диалога (сверху вниз в хронологическом порядке).
    public private(set) var messages: [ConversationMessage]

    /// Текущее состояние верхней и нижней градиентных масок при вертикальном скролле.
    public private(set) var scrollFadeState: ScrollEdgeFadeState = .hidden

    // MARK: - Состояния интерактивности (AC-1, AC-3, AC-4, AC-6, AC-7, AC-9)

    /// Идентификаторы развёрнутых (80% ширины) длинных бабблов сообщений пользователя.
    public private(set) var expandedUserMessageIDs: Set<UUID> = []

    /// Идентификаторы сообщений агента, в которых пользователь явно свернул группу `Worked for Xs`.
    public private(set) var collapsedWorkedGroupMessageIDs: Set<UUID> = []

    /// Идентификаторы развёрнутых строк-аккордеонов отдельных шагов кодинг-инструментов/процессов.
    public private(set) var expandedStepIDs: Set<UUID> = []

    /// Активное состояние модального окна подтверждения отката диалога к чекпоинту (AC-3).
    public var activeUndoConfirmation: ConversationUndoConfirmationState? = nil

    /// Идентификатор сообщения, текст которого был недавно скопирован в буфер обмена.
    public private(set) var copiedMessageID: UUID? = nil

    /// Ключ блока кода, содержимое которого было недавно скопировано в буфер обмена.
    public private(set) var copiedCodeBlockKey: String? = nil

    /// Идентификатор активного видимого промпта пользователя для подсветки в левом dot-рейле (AC-9).
    public var activeVisibleUserMessageID: UUID? = nil

    /// Зафиксированные вертикальные смещения (`minY` в координатном пространстве `ScrollView`) промптов пользователя для динамического отслеживания активной точки при скролле (AC-9).
    private var userPromptScrollOffsetsByID: [UUID: CGFloat] = [:]

    /// Последняя известная высота видимой области `ScrollView` для расчёта активного якоря.
    private var lastKnownViewportHeight: CGFloat = 0

    // MARK: - Колбэки интеграции (WorkspaceAgentSession / WorkspaceViewModel)

    /// Запрос на копирование текста в системный буфер обмена macOS.
    public var onCopyTextRequested: ((String) -> Void)?

    /// Запрос на открытие файла в Finder из чипа вложения или строки аккордеона.
    public var onRevealInFinderRequested: ((String) -> Void)?

    /// Уведомление о подтверждении отката диалога к чекпоинту (AC-3).
    public var onUndoConfirmed: ((ConversationUndoConfirmationState) -> Void)?

    /// Уведомление о выборе варианта в интерактивной карточке /grill-me (AC-6).
    public var onSelectGrillOption: ((UUID, InteractiveGrillOption) -> Void)?

    /// Запрос на исполнение плана (Proceed) по нажатию кнопки под ходом /plan (AC-7).
    public var onProceedWithPlan: ((UUID) -> Void)?

    /// Запрос на открытие модального окна живого браузера `AgentBrowserModalView` в 1 клик со строки браузерного шага (`con-runtime-hardened-browser AC-8`).
    public var onOpenLiveBrowserRequested: (() -> Void)?

    // MARK: - Вычисляемые свойства

    /// Идентификатор последнего сообщения для плавной автоматической прокрутки вниз при отправке нового сообщения.
    public var lastMessageID: UUID? {
        messages.last?.id
    }

    /// Показывает, пуст ли поток сообщений диалога в данный момент.
    public var isEmpty: Bool {
        messages.isEmpty
    }

    /// Все сообщения-промпты пользователя для построения левого dot-рейла навигации (AC-9).
    public var userPromptAnchors: [ConversationMessage] {
        messages.filter { $0.role == .user }
    }

    public init(initialMessages: [ConversationMessage] = []) {
        self.messages = initialMessages
        self.activeVisibleUserMessageID = initialMessages.last(where: { $0.role == .user })?.id
    }

    // MARK: - Добавление и замена сообщений

    /// Единая точка добавления непустого сообщения любой роли в поток вывода диалога (`DRY`).
    @discardableResult
    public func appendMessage(
        role: ConversationMessageRole,
        text: String,
        isStreaming: Bool = false
    ) -> ConversationMessage? {
        guard let sanitizedText = text.trimmedNonEmpty else {
            return nil
        }
        let message = ConversationMessage(role: role, text: sanitizedText, isStreaming: isStreaming)
        messages.append(message)
        if role == .user {
            activeVisibleUserMessageID = message.id
        }
        return message
    }

    /// Добавляет отправленный пользователем промпт с опциональными вложениями контекста, @-меншенами, меткой времени и вызванной Slash-командой (AC-1, AC-8, AC-11).
    @discardableResult
    public func appendUserPrompt(
        _ rawPrompt: String,
        id: UUID = UUID(),
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        timestamp: Date = Date(),
        invokedSlashCommandSlug: String? = nil
    ) -> ConversationMessage? {
        guard let sanitizedText = rawPrompt.trimmedNonEmpty else {
            return nil
        }
        let message = ConversationMessage(
            id: id,
            role: .user,
            text: sanitizedText,
            isStreaming: false,
            timestamp: timestamp,
            attachments: attachments,
            mentions: mentions,
            invokedSlashCommandSlug: invokedSlashCommandSlug
        )
        messages.append(message)
        activeVisibleUserMessageID = message.id
        return message
    }

    /// Добавляет новое сообщение или потоковый ответ от агента в ленту вывода.
    @discardableResult
    public func appendAgentMessage(_ text: String, isStreaming: Bool = false) -> ConversationMessage? {
        appendMessage(role: .agent, text: text, isStreaming: isStreaming)
    }

    /// Полная замена сообщений диалога при смене сессии или загрузке истории без дублирования состояния.
    public func replaceMessages(_ newMessages: [ConversationMessage]) {
        messages = newMessages
        userPromptScrollOffsetsByID.removeAll()
        activeVisibleUserMessageID = newMessages.last(where: { $0.role == .user })?.id
        activeUndoConfirmation = nil
    }

    /// Синхронизирует идентификатор последнего пользовательского промпта с персистентным `eventID` из `JSONL` (AC-3).
    public func synchronizeLastUserMessageID(_ eventID: UUID) {
        guard let lastUserIndex = messages.lastIndex(where: { $0.role == .user }) else {
            return
        }
        let previousID = messages[lastUserIndex].id
        guard previousID != eventID else {
            return
        }
        messages[lastUserIndex].id = eventID
        if expandedUserMessageIDs.remove(previousID) != nil {
            expandedUserMessageIDs.insert(eventID)
        }
        if let savedOffset = userPromptScrollOffsetsByID.removeValue(forKey: previousID) {
            userPromptScrollOffsetsByID[eventID] = savedOffset
        }
        if activeVisibleUserMessageID == previousID {
            activeVisibleUserMessageID = eventID
        }
        if copiedMessageID == previousID {
            copiedMessageID = eventID
        }
    }

    // MARK: - Потоковая телеметрия сообщений и шагов

    /// Дописывает потоковый фрагмент (`chunk`) к текущему активному сообщению агента или создаёт новое потоковое сообщение.
    public func appendStreamingChunk(_ chunk: String) {
        guard !chunk.isEmpty else {
            return
        }
        if let lastIndex = messages.indices.last,
           messages[lastIndex].role == .agent,
           messages[lastIndex].isStreaming {
            messages[lastIndex].text += chunk
        } else {
            let message = ConversationMessage(role: .agent, text: chunk, isStreaming: true)
            messages.append(message)
        }
    }

    /// Прикрепляет шаг внешнего хука сессии или промпта к активному ходу агента (AC-4).
    public func appendExternalHookStep(_ step: ConversationAgentStepItem) {
        if let lastIndex = messages.indices.last, messages[lastIndex].role == .agent {
            messages[lastIndex].externalHookSteps.append(step)
        } else {
            let agentMessage = ConversationMessage(
                role: .agent,
                text: "",
                isStreaming: true,
                externalHookSteps: [step]
            )
            messages.append(agentMessage)
        }
    }

    /// Добавляет или обновляет шаг выполнения процесса (инструмента) внутри активного хода агента (AC-4, AC-6).
    public func upsertExecutionStep(_ step: ConversationAgentStepItem) {
        let hasFileChanges = step.hasFileChanges

        if let lastIndex = messages.indices.last, messages[lastIndex].role == .agent {
            if let stepIndex = messages[lastIndex].executionSteps.firstIndex(where: { $0.id == step.id }) {
                messages[lastIndex].executionSteps[stepIndex] = step
            } else {
                messages[lastIndex].executionSteps.append(step)
            }
            if hasFileChanges {
                messages[lastIndex].hasFileChangesInTurn = true
            }
        } else {
            let agentMessage = ConversationMessage(
                role: .agent,
                text: "",
                isStreaming: true,
                executionSteps: [step],
                hasFileChangesInTurn: hasFileChanges
            )
            messages.append(agentMessage)
        }
    }

    /// Завершает потоковую генерацию последнего сообщения агента, фиксируя общую длительность и финализируя шаги.
    public func finishStreaming(totalDurationMilliseconds: Int? = nil) {
        guard let lastIndex = messages.indices.last,
              messages[lastIndex].isStreaming else {
            return
        }
        messages[lastIndex].isStreaming = false

        for stepIndex in messages[lastIndex].executionSteps.indices {
            if messages[lastIndex].executionSteps[stepIndex].status == .running {
                messages[lastIndex].executionSteps[stepIndex].status = .succeeded
            }
        }
        for hookIndex in messages[lastIndex].externalHookSteps.indices {
            if messages[lastIndex].externalHookSteps[hookIndex].status == .running {
                messages[lastIndex].externalHookSteps[hookIndex].status = .succeeded
            }
        }

        if let totalDurationMilliseconds {
            messages[lastIndex].totalWorkedDurationMilliseconds = totalDurationMilliseconds
        } else {
            let sumDuration = messages[lastIndex].resolvedWorkedDurationMilliseconds
            if sumDuration > 0 {
                messages[lastIndex].totalWorkedDurationMilliseconds = sumDuration
            }
        }
    }

    /// Завершает потоковую генерацию при ошибке выполнения, сохраняя все уже выполненные шаги (`executionSteps`, `externalHookSteps`) и накопленный текст хода.
    public func finishStreamingWithError(_ errorMessage: String, totalDurationMilliseconds: Int? = nil) {
        let trimmedError = errorMessage.trimmedNonEmpty ?? errorMessage
        guard let lastIndex = messages.indices.last,
              messages[lastIndex].role == .agent,
              messages[lastIndex].isStreaming else {
            appendAgentMessage(trimmedError)
            return
        }

        messages[lastIndex].isStreaming = false

        for stepIndex in messages[lastIndex].executionSteps.indices {
            if messages[lastIndex].executionSteps[stepIndex].status == .running {
                messages[lastIndex].executionSteps[stepIndex].status = .failed
            }
        }
        for hookIndex in messages[lastIndex].externalHookSteps.indices {
            if messages[lastIndex].externalHookSteps[hookIndex].status == .running {
                messages[lastIndex].externalHookSteps[hookIndex].status = .failed
            }
        }

        if messages[lastIndex].text.trimmedNonEmpty == nil {
            messages[lastIndex].text = trimmedError
        } else {
            messages[lastIndex].text += "\(CognitiveNodeChainExecutor.paragraphSeparator)\(trimmedError)"
        }

        if let totalDurationMilliseconds {
            messages[lastIndex].totalWorkedDurationMilliseconds = totalDurationMilliseconds
        } else {
            let sumDuration = messages[lastIndex].resolvedWorkedDurationMilliseconds
            if sumDuration > 0 {
                messages[lastIndex].totalWorkedDurationMilliseconds = sumDuration
            }
        }
    }

    /// Применяет структурированные метаданные Slash-команд (/grill-me, /plan) к завершённому ходу агента и очищает текст от служебных XML-конвертов (AC-6, AC-7).
    public func applyCompletedTurnMetadata(
        eventID: UUID,
        cleanedText: String,
        grillQuestion: InteractiveGrillQuestionPayload?,
        hasActionablePlan: Bool
    ) {
        if let targetIndex = messages.lastIndex(where: { $0.id == eventID }) ?? messages.lastIndex(where: { $0.role == .agent }) {
            messages[targetIndex].id = eventID
            messages[targetIndex].text = cleanedText
            messages[targetIndex].grillQuestionPayload = grillQuestion
            messages[targetIndex].hasActionablePlanArtifact = hasActionablePlan
            messages[targetIndex].isStreaming = false
        } else {
            let completedMessage = ConversationMessage(
                id: eventID,
                role: .agent,
                text: cleanedText,
                isStreaming: false,
                grillQuestionPayload: grillQuestion,
                hasActionablePlanArtifact: hasActionablePlan
            )
            messages.append(completedMessage)
        }
    }

    /// Добавляет сообщение-разделитель семантического чекпоинта сжатия контекста (/compact) в конец ленты вывода (AC-10).
    public func appendCompactionCheckpoint(_ checkpointMessage: ConversationMessage) {
        guard !messages.contains(where: { $0.id == checkpointMessage.id }) else {
            return
        }
        messages.append(checkpointMessage)
    }

    /// Сбрасывает незавершённое потоковое сообщение агента при переключении на фолбэк-модель на первом шаге (если в ходе ещё нет выполненных шагов инструментов, удаляет пустой черновик; если шаги уже есть — сохраняет их).
    public func discardActiveStreamingMessageIfNeeded() {
        guard let lastIndex = messages.indices.last,
              messages[lastIndex].role == .agent,
              messages[lastIndex].isStreaming else {
            return
        }
        if messages[lastIndex].executionSteps.isEmpty && messages[lastIndex].externalHookSteps.isEmpty {
            messages.remove(at: lastIndex)
        } else {
            messages[lastIndex].text = ""
        }
    }

    // MARK: - Управление раскрытием элементов интерфейса (AC-1, AC-4, AC-6)

    public func isUserMessageExpanded(_ id: UUID) -> Bool {
        expandedUserMessageIDs.contains(id)
    }

    public func toggleUserMessageExpansion(_ id: UUID) {
        expandedUserMessageIDs.toggle(id)
    }

    public func isWorkedGroupCollapsed(for messageID: UUID) -> Bool {
        collapsedWorkedGroupMessageIDs.contains(messageID)
    }

    public func toggleWorkedGroup(for messageID: UUID) {
        collapsedWorkedGroupMessageIDs.toggle(messageID)
    }

    public func isStepExpanded(_ stepID: UUID) -> Bool {
        expandedStepIDs.contains(stepID)
    }

    public func toggleStepExpansion(_ stepID: UUID) {
        expandedStepIDs.toggle(stepID)
    }

    // MARK: - Копирование и откат диалога (AC-2, AC-3, AC-7)

    public func copyUserMessage(_ message: ConversationMessage) {
        copiedMessageID = message.id
        onCopyTextRequested?(message.text)
    }

    public func copyCodeBlock(code: String, blockKey: String) {
        copiedCodeBlockKey = blockKey
        onCopyTextRequested?(code)
    }

    /// Выбирает вариант ответа в интерактивной карточке вопроса `/grill-me`, обновляет состояние сообщения и вызывает внешний колбэк (AC-6).
    public func selectGrillOption(_ option: InteractiveGrillOption, forMessageID messageID: UUID) {
        if let index = messages.firstIndex(where: { $0.id == messageID }) {
            if var payload = messages[index].grillQuestionPayload {
                payload.selectedOptionID = option.id
                messages[index].grillQuestionPayload = payload
            }
        }
        onSelectGrillOption?(messageID, option)
    }

    /// Запускает реализацию утверждённого плана (/plan Proceed) для указанного хода агента (AC-7).
    public func proceedWithPlan(forMessageID messageID: UUID) {
        onProceedWithPlan?(messageID)
    }

    public func requestUndo(for message: ConversationMessage) {
        guard message.role == .user,
              let index = messages.firstIndex(where: { $0.id == message.id }) else {
            return
        }
        let hasChanges = messages[index...].contains { msg in
            msg.hasFileChangesInTurn || msg.executionSteps.contains(where: \.hasFileChanges)
        }
        activeUndoConfirmation = ConversationUndoConfirmationState(
            messageID: message.id,
            promptText: message.text,
            attachments: message.attachments,
            mentions: message.mentions,
            hasFileChangesFromTurnOnward: hasChanges
        )
    }

    public func setUndoRevertFileChanges(_ revert: Bool) {
        activeUndoConfirmation?.revertFileChanges = revert
    }

    public func cancelUndoConfirmation() {
        activeUndoConfirmation = nil
    }

    @discardableResult
    public func confirmUndo() -> ConversationUndoConfirmationState? {
        guard let state = activeUndoConfirmation else {
            return nil
        }
        if let index = messages.firstIndex(where: { $0.id == state.messageID }) {
            messages.removeSubrange(index...)
        }
        activeUndoConfirmation = nil
        activeVisibleUserMessageID = messages.last(where: { $0.role == .user })?.id
        onUndoConfirmed?(state)
        return state
    }

    // MARK: - Очистка и динамическое отслеживание скролла (AC-9)

    /// Явно выбирает целевой якорь промпта при клике по точке в навигационном рейле (AC-9).
    public func selectUserPromptAnchor(_ messageID: UUID) {
        activeVisibleUserMessageID = messageID
    }

    /// Обновляет вертикальное положение (`minY` относительно области просмотра `ScrollView`) промпта пользователя
    /// и динамически пересчитывает активную точку в навигационном рейле при скролле вверх и вниз (AC-9).
    public func updateUserPromptScrollOffset(
        _ minY: CGFloat,
        for messageID: UUID,
        viewportHeight: CGFloat
    ) {
        userPromptScrollOffsetsByID[messageID] = minY
        if viewportHeight > 0 {
            lastKnownViewportHeight = viewportHeight
        }
        recalculateActiveVisibleUserPrompt()
    }

    private func recalculateActiveVisibleUserPrompt() {
        let anchors = userPromptAnchors
        guard !anchors.isEmpty else {
            activeVisibleUserMessageID = nil
            return
        }

        // Если скролл находится в самом низу (есть верхнее затухание, но нет нижнего), подсвечиваем последний промпт
        if scrollFadeState.showTopFade && !scrollFadeState.showBottomFade,
           let lastAnchorID = anchors.last?.id,
           let lastMinY = userPromptScrollOffsetsByID[lastAnchorID],
           lastMinY <= max(1, lastKnownViewportHeight) {
            if activeVisibleUserMessageID != lastAnchorID {
                activeVisibleUserMessageID = lastAnchorID
            }
            return
        }

        // Пороговая линия активации якоря — середина (50%) видимой высоты ScrollView
        let activationLineY = max(1, lastKnownViewportHeight) * ThemeDimensions.standard.workspace.outputAnchorViewportActivationRatio

        var candidateID: UUID? = nil
        for anchor in anchors {
            guard let offsetY = userPromptScrollOffsetsByID[anchor.id] else { continue }
            if offsetY <= activationLineY {
                candidateID = anchor.id
            }
        }

        let resolvedID = candidateID ?? anchors.first?.id
        if let resolvedID, activeVisibleUserMessageID != resolvedID {
            activeVisibleUserMessageID = resolvedID
        }
    }

    /// Очищает всю историю текущего потока вывода и сбрасывает все интерактивные состояния.
    public func clearMessages() {
        messages.removeAll()
        expandedUserMessageIDs.removeAll()
        collapsedWorkedGroupMessageIDs.removeAll()
        expandedStepIDs.removeAll()
        userPromptScrollOffsetsByID.removeAll()
        activeUndoConfirmation = nil
        activeVisibleUserMessageID = nil
        copiedMessageID = nil
        copiedCodeBlockKey = nil
        scrollFadeState = .hidden
    }

    /// Обновляет состояние верхней и нижней градиентных масок затухания краёв при вертикальном скролле.
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        if scrollFadeState != newState {
            scrollFadeState = newState
            recalculateActiveVisibleUserPrompt()
        }
    }
}

//
//  AgentOutputViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/ViewModels
//  Изолированная ViewModel безрамочной области вывода текста диалога агента: управление потоком сообщений и маской скролла (SOLID / SRP / DRY / @Observable)
//

import Foundation
import Observation

/// Изолированная модель состояния безрамочной области вывода текста диалога (`Features.AgentOutput`).
/// Располагается между верхней секцией `Workspace` и нижним `PromptComposerView`.
/// Отвечает исключительно за:
/// 1. Хранение и обновление потока сообщений диалога (`messages: [ConversationMessage]`).
/// 2. Добавление промптов пользователя (`appendUserPrompt(_:)`) и ответов/потоковых чанков агента (`appendAgentMessage(_:)` / `appendStreamingChunk(_:)`).
/// 3. Хранение состояния градиентной маски скролла (`scrollFadeState: ScrollEdgeFadeState`) через единый механизм `Core/Components`.
@Observable
@MainActor
public final class AgentOutputViewModel {
    /// Упорядоченный поток сообщений диалога (сверху вниз в хронологическом порядке).
    public private(set) var messages: [ConversationMessage]

    /// Текущее состояние верхней и нижней градиентных масок при вертикальном скролле.
    public private(set) var scrollFadeState: ScrollEdgeFadeState = .hidden

    /// Идентификатор последнего сообщения для плавной автоматической прокрутки вниз при отправке нового сообщения.
    public var lastMessageID: UUID? {
        messages.last?.id
    }

    /// Показывает, пуст ли поток сообщений диалога в данный момент.
    public var isEmpty: Bool {
        messages.isEmpty
    }

    public init(initialMessages: [ConversationMessage] = []) {
        self.messages = initialMessages
    }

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
        return message
    }

    /// Добавляет отправленный пользователем промпт в поток вывода диалога (игнорируя пустые/пробельные строки).
    @discardableResult
    public func appendUserPrompt(_ rawPrompt: String) -> ConversationMessage? {
        appendMessage(role: .user, text: rawPrompt)
    }

    /// Добавляет новое сообщение или потоковый ответ от агента в ленту вывода.
    @discardableResult
    public func appendAgentMessage(_ text: String, isStreaming: Bool = false) -> ConversationMessage? {
        appendMessage(role: .agent, text: text, isStreaming: isStreaming)
    }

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

    /// Завершает потоковую генерацию последнего сообщения агента.
    public func finishStreaming() {
        guard let lastIndex = messages.indices.last,
              messages[lastIndex].isStreaming else {
            return
        }
        messages[lastIndex].isStreaming = false
    }

    /// Удаляет незавершённое потоковое сообщение агента при переключении на фолбэк-модель после обрыва потока (`AC-6`).
    public func discardActiveStreamingMessageIfNeeded() {
        guard let lastIndex = messages.indices.last,
              messages[lastIndex].role == .agent,
              messages[lastIndex].isStreaming else {
            return
        }
        messages.remove(at: lastIndex)
    }

    /// Очищает всю историю текущего потока вывода и сбрасывает маску скролла.
    public func clearMessages() {
        messages.removeAll()
        scrollFadeState = .hidden
    }

    /// Обновляет состояние верхней и нижней градиентных масок затухания краёв при вертикальном скролле.
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        if scrollFadeState != newState {
            scrollFadeState = newState
        }
    }
}

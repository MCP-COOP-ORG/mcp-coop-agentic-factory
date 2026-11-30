// ABOUTME: Domain/Entities/LLMChatEntities.swift
// ROLE: Доменные сущности сообщений (LLMChatMessage), изображений и параметров запроса к LLM.
// BOUNDARIES: Запрещены сетевой транспорт URLSession, разбор SSE и UI-компоненты.
// CONTEXT: Канонические структуры сообщений чата, ролей диалога и параметров генерации для запросов к LLM.

import Foundation

/// Мультимодальное изображение (base64), прикреплённое к сообщению диалога для отправки в Vision API.
package struct LLMChatImageAttachment: Sendable, Equatable, Hashable, Codable {
    package let fileName: String
    package let mimeType: String
    package let base64Data: String

    package init(fileName: String, mimeType: String, base64Data: String) {
        self.fileName = fileName
        self.mimeType = mimeType
        self.base64Data = base64Data
    }
}

/// Доменная сущность сообщения диалога для отправки в LLM.
package struct LLMChatMessage: Sendable, Equatable, Hashable, Codable {
    package let role: ConversationMessageRole
    package let content: String
    package let imageAttachments: [LLMChatImageAttachment]
    package let toolCalls: [AgentToolCall]
    package let toolCallID: String?
    package let toolName: String?
    package let isToolError: Bool

    package init(
        role: ConversationMessageRole,
        content: String,
        imageAttachments: [LLMChatImageAttachment] = [],
        toolCalls: [AgentToolCall] = [],
        toolCallID: String? = nil,
        toolName: String? = nil,
        isToolError: Bool = false
    ) {
        self.role = role
        self.content = content
        self.imageAttachments = imageAttachments
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
        self.toolName = toolName
        self.isToolError = isToolError
    }

    /// Фабрика сообщения с результатом работы инструмента для возврата в LLM.
    package static func toolResult(_ result: AgentToolResult) -> LLMChatMessage {
        LLMChatMessage(
            role: .user,
            content: result.content,
            toolCalls: [],
            toolCallID: result.toolCallID,
            toolName: result.toolName,
            isToolError: result.isError
        )
    }

    /// Возвращает копию сообщения с обновлённым текстом content, сохраняя метаданные.
    package func replacingContent(_ newContent: String) -> LLMChatMessage {
        LLMChatMessage(
            role: role,
            content: newContent,
            imageAttachments: imageAttachments,
            toolCalls: toolCalls,
            toolCallID: toolCallID,
            toolName: toolName,
            isToolError: isToolError
        )
    }
}

/// Детерминированные хинты серверного префиксного KV-кеширования.
package struct LLMPromptCacheHints: Sendable, Equatable, Hashable, Codable {
    package let promptCacheKey: String
    package let prefixSignatureHash: String
    package let isExplicitBreakpointEnabled: Bool

    package init(
        promptCacheKey: String,
        prefixSignatureHash: String = "",
        isExplicitBreakpointEnabled: Bool = true
    ) {
        self.promptCacheKey = promptCacheKey
        self.prefixSignatureHash = prefixSignatureHash
        self.isExplicitBreakpointEnabled = isExplicitBreakpointEnabled
    }
}

/// Неизменяемый запрос к клиенту потокового вывода LLM.
package struct LLMChatRequest: Sendable, Equatable, Hashable {
    package let model: LLMModelDescriptor
    package let apiKey: String
    package let messages: [LLMChatMessage]
    package let systemPrompt: String?
    package let tools: [AgentToolDefinition]
    package let cacheHints: LLMPromptCacheHints?

    package init(
        model: LLMModelDescriptor,
        apiKey: String,
        messages: [LLMChatMessage],
        systemPrompt: String? = nil,
        tools: [AgentToolDefinition] = [],
        cacheHints: LLMPromptCacheHints? = nil
    ) {
        self.model = model
        self.apiKey = apiKey
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.tools = tools
        self.cacheHints = cacheHints
    }
}

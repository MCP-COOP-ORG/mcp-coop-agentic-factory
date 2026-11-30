// ABOUTME: Domain/ValueObjects/AgentHookEventKind.swift
// ROLE: Типизированные события жизненного цикла агента для подписки хуков (SessionStart, Stop, etc.).
// BOUNDARIES: Запрещены сервисные раннеры хуков и системные вызовы процессов.
// CONTEXT: Перечисление точек перехвата жизненного цикла агента для срабатывания автоматических хуков.

import Foundation

/// Канонические константы и заголовки событий хуков.
package enum AgentHookTokens: Sendable {
    package static let sessionStartDisplayName = "SessionStart"
    package static let userPromptSubmitDisplayName = "UserPromptSubmit"
    package static let preToolUseDisplayName = "PreToolUse"
    package static let postToolUseDisplayName = "PostToolUse"
    package static let stopDisplayName = "Stop"
}

/// События жизненного цикла сессии и шага агента, на которые подписываются хуки в Pipeline и Harness.
package enum AgentHookEventKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    /// Старт или восстановление сессии агента.
    case sessionStart = "session_start"
    /// Отправка промпта пользователем до передачи в рантайм.
    case userPromptSubmit = "user_prompt_submit"
    /// Проверка перед вызовом инструмента или подпроцесса.
    case preToolUse = "pre_tool_use"
    /// Проверка после завершения вызова инструмента.
    case postToolUse = "post_tool_use"
    /// Завершение шага или сессии агента.
    case stop

    package var id: String {
        rawValue
    }

    /// Каноническое название события хука для отображения в таймлайне и логах.
    package var displayName: String {
        switch self {
        case .sessionStart:
            AgentHookTokens.sessionStartDisplayName
        case .userPromptSubmit:
            AgentHookTokens.userPromptSubmitDisplayName
        case .preToolUse:
            AgentHookTokens.preToolUseDisplayName
        case .postToolUse:
            AgentHookTokens.postToolUseDisplayName
        case .stop:
            AgentHookTokens.stopDisplayName
        }
    }
}

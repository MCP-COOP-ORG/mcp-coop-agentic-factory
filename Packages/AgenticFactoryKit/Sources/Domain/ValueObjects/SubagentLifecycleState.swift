// ABOUTME: Domain/ValueObjects/SubagentLifecycleState.swift
// ROLE: Состояние жизненного цикла резидентного саб-агента (sleeping, working, standby, stopped).
// BOUNDARIES: Запрещены сервисные координаторы рантайма и изменяемые состояния.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Состояние жизненного цикла резидентного саб-агента в рамках сессии диалога.
package enum SubagentLifecycleState: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    /// Холодный старт чата или состояние после ручного/декларативного сброса памяти.
    case sleeping = "sleeping"
    /// Саб-агент активно выполняет делегированную задачу в изолированном цикле.
    case working = "working"
    /// Саб-агент завершил ход и удерживает тёплую изолированную память и серверный KV-кэш.
    case standby = "standby"
    /// Выполнение саб-агента было принудительно остановлено пользователем.
    case stopped = "stopped"

    package var id: String { rawValue }

    /// Признак активного выполнения задачи в данный момент.
    package var isWorking: Bool {
        self == .working
    }

    /// Признак того, что саб-агент удерживает непустой контекст сессии.
    package var hasWarmMemory: Bool {
        switch self {
        case .sleeping:
            return false
        case .working, .standby, .stopped:
            return true
        }
    }
}

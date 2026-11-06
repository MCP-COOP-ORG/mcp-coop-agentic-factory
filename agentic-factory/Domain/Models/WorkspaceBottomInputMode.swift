//
//  WorkspaceBottomInputMode.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Доменный режим отображения нижнего слота рабочей области: Промпт или Встроенный Терминал (Clean Architecture / SOLID / Sendable)
//

import Foundation

/// Режим отображения нижнего контейнера рабочей области Workspace:
/// ввод промпта агента (`.prompt`) или встроенный интерактивный PTY-терминал (`.terminal`).
nonisolated public enum WorkspaceBottomInputMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case prompt
    case terminal

    public var id: String { rawValue }
    public var isTerminal: Bool { self == .terminal }
}

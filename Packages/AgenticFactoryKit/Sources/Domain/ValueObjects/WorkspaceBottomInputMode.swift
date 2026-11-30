// ABOUTME: Domain/ValueObjects/WorkspaceBottomInputMode.swift
// ROLE: Доменный режим отображения нижнего слота рабочей области: ввод промпта или терминал.
// BOUNDARIES: Запрещены зависимости от SwiftUI и представлений нижнего бара.
// CONTEXT: Режимы переключения нижней панели рабочего пространства между полем ввода чата и терминалом.

import Foundation

/// Режим отображения нижнего слота рабочей области: ввод промпта (.prompt) или PTY-терминал (.terminal).
package enum WorkspaceBottomInputMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case prompt
    case terminal

    package var id: String {
        rawValue
    }

    package var isTerminal: Bool {
        self == .terminal
    }
}

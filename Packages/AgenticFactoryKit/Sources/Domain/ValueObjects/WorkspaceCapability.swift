// ABOUTME: Domain/ValueObjects/WorkspaceCapability.swift
// ROLE: Битовая маска прав сессии агента (Zero-Trust Authority) над файловой системой и процессами.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и логика валидации путей.
// CONTEXT: Битовая маска прав доступа агента к операциям с файлами, сетевым сокетам и порождению процессов.

import Foundation

/// Набор разрешённых операций (Capabilities) для конкретной сессии агента в рамках Zero-Trust границы.
package struct WorkspaceCapability: OptionSet, Sendable, Equatable, Hashable, Codable {
    package let rawValue: UInt32

    package init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// Право чтения файлов внутри канонического корня рабочей области.
    package static let readWorkspace = WorkspaceCapability(rawValue: 1 << 0)
    /// Право записи в незащищённые пути рабочей области.
    package static let writeWorkspace = WorkspaceCapability(rawValue: 1 << 1)
    /// Право создания изолированного git worktree или APFS CoW-снапшота для субагентов.
    package static let createWorktree = WorkspaceCapability(rawValue: 1 << 2)
    /// Право исполнения верифицированных хуков внутри песочницы.
    package static let executeSandboxedHook = WorkspaceCapability(rawValue: 1 << 3)
    /// Право исполнения изолированных инструментов внутри песочницы.
    package static let executeSandboxedTool = WorkspaceCapability(rawValue: 1 << 4)

    /// Стандартный набор прав для изолированной Scratch-сессии («Разговор вне папок»).
    package static let defaultScratchCapabilities: WorkspaceCapability = [
        .readWorkspace,
        .writeWorkspace,
        .executeSandboxedHook,
        .executeSandboxedTool
    ]

    /// Стандартный набор прав для открытой папки проекта.
    package static let defaultProjectCapabilities: WorkspaceCapability = [
        .readWorkspace,
        .writeWorkspace,
        .createWorktree,
        .executeSandboxedHook,
        .executeSandboxedTool
    ]
}

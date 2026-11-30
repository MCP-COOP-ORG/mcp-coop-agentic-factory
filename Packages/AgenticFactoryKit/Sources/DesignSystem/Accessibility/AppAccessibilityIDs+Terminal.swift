// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Terminal.swift
// ROLE: Канонические accessibility-идентификаторы контейнера встроенного PTY-терминала и элементов строки статуса.
// BOUNDARIES: Чистые статические строковые константы через AppAccessibilityIDs.scopedID; без импортов SwiftTerm и AppKit.
// CONTEXT: Обеспечивает стабильные UI-селекторы для контейнера WorkspaceTerminalWidget и контролов управления сессией.

package extension AppAccessibilityIDs {
    enum Terminal {
        package static let container = AppAccessibilityIDs.scopedID("terminal", "container")
        package static let surface = AppAccessibilityIDs.scopedID("terminal", "surface")
        package static let statusBar = AppAccessibilityIDs.scopedID("terminal", "statusBar")
        package static let workingDirectoryBadge = AppAccessibilityIDs.scopedID("terminal", "workingDirectoryBadge")
        package static let clearButton = AppAccessibilityIDs.scopedID("terminal", "clearButton")
        package static let restartButton = AppAccessibilityIDs.scopedID("terminal", "restartButton")
        package static let emptyState = AppAccessibilityIDs.scopedID("terminal", "emptyState")
    }
}

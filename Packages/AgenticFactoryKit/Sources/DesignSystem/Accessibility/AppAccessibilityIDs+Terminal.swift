// ABOUTME: Accessibility identifiers for the integrated PTY terminal container and status controls.
// ROLE: Centralizes UI test selectors for FeatureTerminal inside DesignSystem.
// BOUNDARIES: Pure static string constants via AppAccessibilityIDs.scopedID; no SwiftTerm or AppKit imports.
// CONTEXT: Attached to WorkspaceTerminalWidget and its embedded terminal surface.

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

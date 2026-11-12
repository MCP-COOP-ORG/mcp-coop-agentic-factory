# FeatureTerminal

Isolated `@MainActor` widget module wrapping the interactive PTY login shell and per-session terminal pool. This is the only target in `AgenticFactoryKit` that links the external `SwiftTerm` package (`internal import SwiftTerm`), preventing terminal rebuilds from affecting other features. Synchronizes ANSI palettes dynamically with `DesignSystem` themes and mounts into any bottom dock, split pane, or tab slot.

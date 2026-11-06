---
id: "module:feature.workspace-terminal"
entityType: "Module"
title: "Features.WorkspaceTerminal — Native SwiftTerm PTY Terminal Engine, Session Pool, and Dynamic Theme Adapter"
layer: "Features"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift", "swiftui", "appkit", "swiftterm", "pty", "terminal", "session-pool", "theme-adapter"]
source_files:
  - "agentic-factory/Features/WorkspaceTerminal/Models/WorkspaceTerminalThemeAdapter.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionController.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionPool.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Views/WorkspaceTerminalView.swift"
  - "agentic-factoryTests/Features/WorkspaceTerminal/WorkspaceTerminalSessionPoolTests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:workspace.integrated-terminal"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: `Features.WorkspaceTerminal` (`module:feature.workspace-terminal`)

## Responsibility
Provides the native interactive PTY terminal feature embedded in the bottom slot of `WorkspaceView` (`AC-1 .. AC-8` of `contract:workspace.integrated-terminal`), decomposed into four single-responsibility (`SRP`) files:
1. **`WorkspaceTerminalThemeAdapter`**: Pure `@MainActor` adapter mapping `ThemePalette` (`WarmGraphiteTheme` / `LightTheme`) to `SwiftTerm.LocalProcessTerminalView` (`nativeBackgroundColor`, `nativeForegroundColor`, `caretColor`, monospaced `12pt` font, and 16-color ANSI palette) on the fly without restarting the shell (`AC-6`).
2. **`WorkspaceTerminalSessionController`**: `@Observable @MainActor` controller managing a single conversation's PTY shell (`$SHELL` / `/bin/zsh -l`), initial and reactive `rootDirectoryPath` synchronization (`cd '<path>' && clear`), automatic shell respawn on `processTerminated` (`exit`), `firstResponder` focus management, and `350ms` debounced `Return` key detection (`onCommandSubmitted` — `AC-1`, `AC-4`, `AC-7`).
3. **`WorkspaceTerminalSessionPool`**: In-memory session registry keyed by conversation `sessionID: UUID`, guaranteeing a single shared terminal instance across `[MA]` and `[SA-1..3]` within the same conversation, preserving scrollback when switching conversations or toggling `Prompt ↔ Terminal`, and terminating child processes when a conversation is deleted (`AC-5`).
4. **`WorkspaceTerminalView`**: Fixed `220pt` (`workspacePromptMaxHeight`) SwiftUI card using the shared `.appBottomInputCardChrome(isFocused:)` modifier and an `NSViewRepresentable` AppKit host mounting `controller.terminalView` with zero internal toolbars (`AC-3`).

---
id: "module:feature.workspace-terminal"
entityType: "Module"
title: "Integrated PTY Terminal Feature"
layer: "Features"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-07"
superseded_by: null
tags: ["integrated-terminal", "swiftterm", "pty-controller", "terminal-session-pool", "ansi-theme-adapter"]
source_files:
  - "agentic-factory/Features/WorkspaceTerminal/Models/WorkspaceTerminalThemeAdapter.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionController.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionPool.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Views/WorkspaceTerminalView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:workspace.integrated-terminal"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: Integrated PTY Terminal Feature (`module:feature.workspace-terminal`)

> Embeds a native `SwiftTerm` interactive PTY shell in the bottom workspace slot with per-conversation session pooling, checkout path synchronization, and live theme adaptation.

## 1. Architectural Responsibility
- Implements the `Features` interactive terminal card occupying the bottom slot of `WorkspaceView` (`220pt` height) when toggled via `Prompt ↔ Terminal` (`⌘J`).
- Pools one persistent PTY shell per conversation (`sessionID`) so scrollback history and running foreground jobs survive agent (`[MA]`/`[SA]`) and tab switches.
- Synchronizes the shell working directory whenever a session switches between `Local Checkout` and `Worktree` or promotes from `Scratch` to `Project`.

## 2. Key Subsystems & Types
- **`WorkspaceTerminalSessionPool`** — `@MainActor` registry keyed by conversation `UUID`, retaining active terminal controllers and terminating PTY child processes on session deletion.
- **`WorkspaceTerminalSessionController`** — `@MainActor @Observable` controller managing the login shell (`$SHELL -l`), directory synchronization, auto-respawn on `exit`, and `350ms` post-command refresh callbacks.
- **`WorkspaceTerminalThemeAdapter`** — Maps `ThemePalette` (`WarmGraphiteTheme` and `LightTheme`) to `LocalProcessTerminalView` background, foreground, caret, and 16-color ANSI tokens on the fly.
- **`WorkspaceTerminalView`** — SwiftUI container applying `.appBottomInputCardChrome(isFocused:)` and hosting `controller.terminalView` via `NSViewRepresentable`.

## 3. Graph Relations
- **Implements / Exposes:** [[con-workspace-integrated-terminal]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-navigation-accessibility]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

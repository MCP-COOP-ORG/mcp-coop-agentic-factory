---
id: "contract:workspace.integrated-terminal"
entityType: "Contract"
title: "Integrated PTY Terminal"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-07"
superseded_by: null
tags: ["integrated-terminal", "swiftterm", "pty-session", "terminal-pool", "ansi-palette"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Integrated PTY Terminal (`contract:workspace.integrated-terminal`)

> Embeds an interactive `SwiftTerm` PTY login shell into the bottom workspace slot with `⌘J` mode switching, per-chat session pooling, dynamic theme sync, and Inspector refresh.

## 1. Scope & Architectural Invariants
- Shares the bottom workspace slot between `PromptComposerView` (`.prompt`) and `WorkspaceTerminalView` (`.terminal`), switched via the trailing icon picker in `WorkspaceBottomControlBarView` or `⌘J`.
- Keeps autonomous agent `run_command` executions strictly isolated inside `SandboxProcessRunner` (`Seatbelt`), while providing the developer with a real login shell (`/bin/zsh -l`) in the active chat's `rootDirectoryPath`.
- Maintains one live `WorkspaceTerminalSessionController` per conversation (`sessionID: UUID`) inside `WorkspaceTerminalSessionPool` so switching agents or chats preserves scrollback and running processes.

## 2. Acceptance Criteria
- **`AC-1` (`SwiftTerm` Real PTY Login Shell):** Wraps `SwiftTerm.LocalProcessTerminalView` running the user's login shell (`$SHELL` or `/bin/zsh -l`) with full Tab completion, history, signals, and ANSI escape support.
- **`AC-2` (Trailing Icon Mode Switcher & `⌘J` Shortcut):** Places `WorkspaceCheckoutSelectorView` on `.leading` and `AppSegmentedTabPicker` (`.sortBarIconOnly`) on `.trailing` of `WorkspaceBottomControlBarView`, toggling `WorkspaceBottomInputMode` via `⌘J`.
- **`AC-3` (Unified Card Height Scale & Shared Chrome):** Applies `.appBottomInputCardChrome(isFocused:)` to both `PromptComposerView` (`100pt..220pt`) and `WorkspaceTerminalView` (fixed `220pt` height).
- **`AC-4` (`rootDirectoryPath` Sync & Auto-Restart on `exit`):** Spawns the shell in `authority.rootDirectoryPath`, restarts it when worktree/project paths change via `synchronizeWorkingDirectory(_:)`, and auto-respawns on `exit`.
- **`AC-5` (In-Memory Per-Chat Session Pool & Cleanup):** Keys `WorkspaceTerminalSessionPool` controllers by `sessionID: UUID` across `[MA]` and `[SA-1..3]`, terminating the PTY process when a conversation is deleted.
- **`AC-6` (Dynamic Theme Synchronization):** Adapts background, foreground, caret, monospaced font, and 16 ANSI colors on the fly via `WorkspaceTerminalThemeAdapter` whenever `WarmGraphiteTheme` or `LightTheme` changes.
- **`AC-7` (Reactive `Inspector -> Changes` & Branch Sync):** Triggers `onTerminalActivityDidOccur` (debounced by `350ms` after pressing `Return` or switching back to `.prompt`) to refresh working-tree changes and artifacts.
- **`AC-8` (Clean Architecture & Zero Magic Tokens):** Keeps `Domain` pure `Foundation`, isolates `SwiftTerm` inside `Features/WorkspaceTerminal`, and centralizes all metrics, symbols, strings, and accessibility IDs in `Core`.

## 3. Key Protocols & Domain Types
- **`WorkspaceBottomInputMode`** — Domain enum (`.prompt`, `.terminal`) driving the bottom workspace slot and segmented icon picker.
- **`WorkspaceTerminalSessionController`** — Main-actor observable controller managing a single chat's `LocalProcessTerminalView`, working directory sync, focus, and auto-restart lifecycle.
- **`WorkspaceTerminalSessionPool`** — Session-indexed registry preserving live terminal controllers across conversation switches and cleaning up terminated chats.
- **`WorkspaceTerminalThemeAdapter`** — Maps `any ThemePalette` into `SwiftTerm` native colors, caret styling, and the 16-color ANSI palette.
- **`AppBottomInputCardChromeModifier`** — Shared `Core/Components` view modifier providing identical surface fill and focus border chrome for prompt and terminal cards.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-components]], [[mod-core-theme]], [[mod-core-navigation-accessibility]], [[mod-feature-workspace-terminal]], [[mod-feature-workspace]], [[mod-app-shell]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

---
id: "contract:navigation.sidebar-command-handling"
entityType: "Contract"
title: "Sidebar Keyboard Commands"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-07"
superseded_by: null
tags: ["responder-chain", "focused-values", "keyboard-shortcuts", "sidebar-commands"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: Sidebar Keyboard Commands (`contract:navigation.sidebar-command-handling`)

> Decouples macOS responder-chain keyboard commands, `FocusedValues` handlers, shortcut definitions, and XCUITest accessibility identifiers from concrete feature ViewModels.

## 1. Scope & Architectural Invariants
- Establishes the `Core/Navigation` and `Core/Accessibility` boundary so `AppShell` menu commands (`⌘F`, `⌘J`, `Esc`) route to active feature ViewModels via SwiftUI `FocusedValues` without tight coupling.
- Centralizes all keyboard shortcut key equivalents inside `AppShortcuts` and all UI automation identifiers inside `AppAccessibilityIDs`.
- Enables deterministic keyboard focus transitions between the collapsible sidebar search field, workspace prompt composer, and integrated terminal.

## 2. Acceptance Criteria
- **`C-1` (Responder-Chain Search Focus Protocol):** Defines `@MainActor public protocol SidebarCommandHandling: AnyObject` with `focusSearch()` (expanding the sidebar if collapsed and focusing the search field) and `unfocusSearch()`.
- **`C-2` (Workspace Input Mode Command Protocol):** Defines `@MainActor public protocol WorkspaceCommandHandling: AnyObject` with `toggleBottomInputMode()` so `⌘J` switches seamlessly between `.prompt` and `.terminal`.
- **`C-3` (`FocusedValues` Environment Bridging):** Exposes `FocusedValues.sidebarCommandHandler` and `FocusedValues.workspaceCommandHandler` entries consumed by macOS menu bar commands and window shortcuts in `AppShell`.
- **`C-4` (Centralized Shortcuts & Accessibility Catalogs):** Stores every `KeyEquivalent` in `AppShortcuts` and every static or dynamic UI element identifier in `AppAccessibilityIDs` for 100% parity with `UITestTokens`.

## 3. Key Protocols & Domain Types
- **`SidebarCommandHandling`** — Main-actor protocol implemented by `SidebarViewModel` to handle `⌘F` search activation and `Esc` focus dismissal.
- **`WorkspaceCommandHandling`** — Main-actor protocol implemented by `WorkspaceViewModel` to handle `⌘J` prompt/terminal mode toggling.
- **`AppShortcuts`** — Static token catalog defining `KeyEquivalent` constants (`focusSearchKey`, `toggleTerminalKey`, and sidebar/conversation shortcuts).
- **`AppAccessibilityIDs`** — Centralized namespace of accessibility identifiers shared across `AppShell`, `Core`, and `Features` views.

## 4. Participating Graph Nodes
- **Modules:** [[mod-core-navigation-accessibility]], [[mod-app-shell]], [[mod-feature-sidebar]], [[mod-feature-workspace]], [[mod-tests-suite]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]]

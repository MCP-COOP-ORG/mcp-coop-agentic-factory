---
id: "module:core.navigation-accessibility"
entityType: "Module"
title: "Focus & Accessibility Tokens"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["focused-values", "accessibility-ids", "keyboard-shortcuts", "responder-chain"]
source_files:
  - "agentic-factory/Core/Navigation/AppFocusedValues.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+AtMentions.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+MCPConnectors.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+ModelsRateLimit.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+SlashCommands.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+WorkspaceTrust.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+LocalPermissions.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+MicroVMShadow.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+BrowserSandbox.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.hardened-browser"
  - type: "IMPLEMENTS"
    target: "contract:runtime.microvm-shadow"
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "EXPOSES"
    target: "contract:navigation.sidebar-command-handling"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Focus & Accessibility Tokens (`module:core.navigation-accessibility`)

> Defines macOS responder-chain focus protocols, global keyboard shortcut tokens, and stable accessibility identifiers shared between the application and UI test suites.

## 1. Architectural Responsibility
- Provides the `Core` navigation command contracts and accessibility identifier registry used across all feature modules and `XCUITest` suites.
- Routes window-specific keyboard commands (`⌘F`, `⌘J`) through SwiftUI `FocusedValues` rather than global `NotificationCenter` broadcasts.
- Enforces deterministic UI test automation by centralizing static and parameterized `accessibilityIdentifier` tokens in one place.

## 2. Key Subsystems & Types
- **`SidebarCommandHandling`** — `@MainActor` protocol exposing responder-chain actions such as focusing the sidebar search field (`requestSearchFocus()`).
- **`FocusedValues.sidebarCommandHandler`** — Custom `FocusedValueKey` binding the active window's `SidebarViewModel` to the macOS menu command bridge.
- **`AppShortcuts`** — Centralized keyboard shortcut definitions (`searchSidebar` `⌘F`, `toggleBottomTerminal` `⌘J`) preventing keybinding collisions.
- **`AppAccessibilityIDs`** — Hierarchical namespace of stable accessibility identifiers for `Sidebar`, `Workspace`, `Inspector`, `PromptComposer`, and `Settings`.

## 3. Graph Relations
- **Implements / Exposes:** [[con-sidebar-command-handling]]
- **Depends On:** None
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

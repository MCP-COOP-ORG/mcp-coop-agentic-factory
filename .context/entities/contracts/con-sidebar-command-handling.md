---
id: "contract:navigation.sidebar-command-handling"
entityType: "Contract"
title: "SidebarCommandHandling & AppShortcuts Navigation Contract"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "navigation", "responder-chain"]
source_files:
  - "agentic-factory/Core/Navigation/AppFocusedValues.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift"
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: `SidebarCommandHandling` (`contract:navigation.sidebar-command-handling`)

## Purpose
Decouples macOS window responder-chain commands (`FocusedValues`), keyboard shortcuts (`AppShortcuts`), and XCUITest accessibility identifiers (`AppAccessibilityIDs`) from concrete feature ViewModels.

## Key Symbols
* **`@MainActor public protocol SidebarCommandHandling: AnyObject`** ([`AppFocusedValues.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift#L12-L18))
  * `func focusSearch()` — expands sidebar if compact and focuses search input.
  * `func unfocusSearch()` — resigns search focus on `Esc` or outside click.
* **`FocusedValues.sidebarCommandHandler`** ([`AppFocusedValues.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift#L21-L24))
* **`public enum AppShortcuts: Sendable`** ([`AppFocusedValues.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift#L27-L32))
* **`public enum AppAccessibilityIDs: Sendable`** ([`AppAccessibilityIDs.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift#L10-L27))

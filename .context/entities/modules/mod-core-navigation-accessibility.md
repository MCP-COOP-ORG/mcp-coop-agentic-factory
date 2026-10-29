---
id: "module:core.navigation-accessibility"
entityType: "Module"
title: "Core Navigation, Shortcuts & Accessibility IDs"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "navigation", "accessibility", "xcuitest"]
source_files:
  - "agentic-factory/Core/Navigation/AppFocusedValues.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift"
relations:
  - type: "EXPOSES"
    target: "contract:navigation.sidebar-command-handling"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Core.Navigation & Accessibility` (`module:core.navigation-accessibility`)

## Responsibility
Houses macOS responder-chain focus protocols (`SidebarCommandHandling`, `FocusedValues`), global keyboard shortcut definitions (`AppShortcuts`), and stable accessibility identifiers (`AppAccessibilityIDs`) shared with UI tests.

## Key Types
* [`SidebarCommandHandling`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift#L12-L18) & [`AppShortcuts`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift#L27-L32)
* [`AppAccessibilityIDs`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift#L10-L27)

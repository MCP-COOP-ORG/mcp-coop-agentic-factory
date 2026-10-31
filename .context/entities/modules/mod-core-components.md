---
id: "module:core.components"
entityType: "Module"
title: "Core Atomic UI Components"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swiftui", "components", "design-system", "scroll-fade"]
source_files:
  - "agentic-factory/Core/Components/AppColumnHeaderView.swift"
  - "agentic-factory/Core/Components/AppDivider.swift"
  - "agentic-factory/Core/Components/AppIconButton.swift"
  - "agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift"
  - "agentic-factory/Core/Components/AppSegmentedTabPicker.swift"
  - "agentic-factory/Core/Components/AppSurfaceCardView.swift"
  - "agentic-factory/Core/Components/SidebarActionRowButton.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Core.Components` (`module:core.components`)

## Responsibility
Reusable, theme-aware atomic SwiftUI views, scroll edge fade modifiers, and generic tab state primitives used across multiple feature modules.

## Key Types
* [`AppColumnHeaderView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppColumnHeaderView.swift#L12-L47) — Unified non-clickable column header with a decorative SF Symbol icon on the left (`AppSymbols.workspace`, `AppSymbols.logs`), configurable alignment (`.leading` / `.center`), and accessibility identifier binding.
* [`AppDivider`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppDivider.swift#L13-L32) — 1pt horizontal or vertical divider styled via `@Environment(\.theme)`.
* [`AppIconButton`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppIconButton.swift#L18-L62) — Icon button supporting `.glass` and `.minimal` hover styles, `isActive` state, tooltips, and accessibility identifiers.
* [`ScrollEdgeFadeState` & `AppScrollEdgeFadeModifier`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift#L12-L93) — Pure scroll offset state evaluator (`ScrollEdgeFadeState.calculate(...)`) and reusable `.appScrollEdgeFade(state:fadeHeight:)` alpha gradient mask modifier shared across `AgentOutputView` and `PromptComposerView`.
* [`AppSegmentedTabItem`, `SegmentedTabState`, `AppSegmentedTabPicker` & `AppTabPlaceholderView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppSegmentedTabPicker.swift#L11-L218) — Open-Closed tab protocol, generic DRY tab state machine (`SegmentedTabState<Tab>`), sliding-capsule segmented tab switcher (`AppSegmentedTabPicker`), and unified placeholder component (`AppTabPlaceholderView`).
* [`AppSurfaceCardView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/AppSurfaceCardView.swift#L12-L37) — Reusable continuous rounded container with customizable surface fill (`surfaceContent` or `surfaceSidebar`), `borderSubtle` stroke, and optional vertical expansion (`expandsVertically`), shared between `SettingsSectionCardView` and `LogsView`.
* [`SidebarActionRowButton`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Components/SidebarActionRowButton.swift#L14-L69) — Full-width or compact navigation/action row button shared between the main sidebar and the settings sidebar.

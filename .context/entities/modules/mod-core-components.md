---
id: "module:core.components"
entityType: "Module"
title: "Shared UI Design Primitives"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["ui-primitives", "info-tiles", "segmented-picker", "inspector-scaffold", "popover-chrome", "scroll-fade"]
source_files:
  - "agentic-factory/Core/Components/AgentLogLevelStyle.swift"
  - "agentic-factory/Core/Components/AgentProcessVisualMap.swift"
  - "agentic-factory/Core/Components/AppActionBannerCardView.swift"
  - "agentic-factory/Core/Components/AppAttachmentChipView.swift"
  - "agentic-factory/Core/Components/AppBottomInputCardChromeModifier.swift"
  - "agentic-factory/Core/Components/AppColumnHeaderView.swift"
  - "agentic-factory/Core/Components/AppDivider.swift"
  - "agentic-factory/Core/Components/AppFlowLayout.swift"
  - "agentic-factory/Core/Components/AppIconButton.swift"
  - "agentic-factory/Core/Components/AppInfoTileListView.swift"
  - "agentic-factory/Core/Components/AppInfoTileView.swift"
  - "agentic-factory/Core/Components/AppInspectorScaffoldPrimitives.swift"
  - "agentic-factory/Core/Components/AppModelCatalogTableView.swift"
  - "agentic-factory/Core/Components/AppPopoverPrimitives.swift"
  - "agentic-factory/Core/Components/AppRelativeTimeFormatter.swift"
  - "agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift"
  - "agentic-factory/Core/Components/AppSegmentedTabPicker.swift"
  - "agentic-factory/Core/Components/AppSurfaceCardView.swift"
  - "agentic-factory/Core/Components/AppTruncatedTextView.swift"
  - "agentic-factory/Core/Components/HoverTracking.swift"
  - "agentic-factory/Core/Components/InfoTileControlRailView.swift"
  - "agentic-factory/Core/Components/InfoTileKindStyle.swift"
  - "agentic-factory/Core/Components/InfoTileSlotButton.swift"
  - "agentic-factory/Core/Components/InfoTileTagChipView.swift"
  - "agentic-factory/Core/Components/InfoTileTopAccessoryView.swift"
  - "agentic-factory/Core/Components/SidebarActionRowButton.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:theme.palette"
  - type: "IMPLEMENTS"
    target: "contract:workspace.agent-output-timeline"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Shared UI Design Primitives (`module:core.components`)

> Provides reusable SwiftUI design primitives, interactive info tiles, segmented tab pickers, and inspector scaffolds shared across all feature modules.

## 1. Architectural Responsibility
- Centralizes shared UI controls and layout primitives in the `Core` layer so feature modules remain completely decoupled from one another.
- Standardizes hover states, drag-and-drop tile reordering, segmented tab selection, scroll edge fade masks, and conditional truncation tooltips.
- Enforces zero magic numbers and strings by consuming all metrics, colors, symbols, and accessibility identifiers exclusively from core design tokens.

## 2. Key Subsystems & Types
- **`AppInfoTileView` & `AppInfoTileListView`** — Universal flat info tile and spring-animated reorderable list supporting hierarchical indentation, pin locks, and wrapping tag chips.
- **`AppSegmentedTabPicker` & `SegmentedTabState`** — Capsule-shaped segmented tab control with `matchedGeometryEffect` selection transitions and generic `AppSortState` filtering.
- **`AppInspectorScaffoldPrimitives`** — Shared stream and collapsible group contracts, view models, and file row chrome reused by `AgentLogs`, `AgentChanges`, and `AgentArtifacts`.
- **`AppIconButton` & `SidebarActionRowButton`** — Standardized `24×24pt` icon slot buttons, menus, and interactive sidebar navigation rows with hover-only surface highlights.
- **`AppSurfaceCardView` & `AppBottomInputCardChromeModifier`** — Rounded surface containers and focus-aware bottom input card borders shared between `PromptComposer` and `WorkspaceTerminal`.
- **`AppTruncatedTextView` & `AppScrollEdgeFadeModifier`** — Single-line truncated text view with overflow-only native tooltips and dynamic top/bottom scroll gradient masks.
- **`AppPopoverPrimitives` & `AgentProcessVisualMap`** — Reusable action popover chrome and semantic icon/color mappings for agent tool and cognitive steps.
- **`InfoTileTopAccessoryView` & `AgentProcessVisualMap` (Subagent Lifecycle)** — Renders subagent lifecycle states (`.sleeping`, `.working`, `.standby`, `.stopped`) and activity ring spinners conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-theme-palette]], [[con-agent-output-interactive-timeline]], [[con-runtime-context-graph]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

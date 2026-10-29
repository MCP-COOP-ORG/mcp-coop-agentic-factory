---
id: "module:feature.sidebar"
entityType: "Module"
title: "Sidebar Feature Module"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swiftui", "sidebar", "navigation", "search", "mvvm"]
source_files:
  - "agentic-factory/Features/Sidebar/Views/SidebarView.swift"
  - "agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarMode.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarSectionKind.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarTopBarView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarSearchBarView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarSectionHeader.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarActionRowButton.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:navigation.sidebar-command-handling"
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "DEPENDS_ON"
    target: "contract:localization.catalog"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Feature.Sidebar` (`module:feature.sidebar`)

## Responsibility
Implements the adaptive macOS sidebar supporting full expanded mode (300pt) and compact icon-only mini-rail mode (52pt), dynamic left/right window placement (`SidebarPlacement`), focus-aware search bar (`⌘F`), collapsible `Projects` and `Conversations` sections, and the footer `Settings` trigger (`⌘,`).

## Key Types
* [`SidebarViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift#L12-L108) — `@MainActor @Observable` state machine conforming to `SidebarCommandHandling`.
* [`SidebarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Views/SidebarView.swift#L12-L154) — Switches between expanded layout and compact mini-rail layout.
* [`SidebarMode` & `SidebarPlacement`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Models/SidebarMode.swift#L11-L59) — Presentation state enums.
* [`SidebarSectionKind`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Models/SidebarSectionKind.swift#L11-L39) — Metadata for `.projects` and `.conversations` sections.
* Components: [`SidebarTopBarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarTopBarView.swift), [`SidebarSearchBarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarSearchBarView.swift), [`SidebarSectionHeader`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarSectionHeader.swift), [`SidebarActionRowButton`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarActionRowButton.swift).

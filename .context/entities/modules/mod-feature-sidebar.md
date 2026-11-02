---
id: "module:feature.sidebar"
entityType: "Module"
title: "Sidebar Feature Module — Two-Level Projects Tree, Standalone Conversations Catalog, Search, Filter & Context Actions"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swiftui", "sidebar", "navigation", "projects", "conversations", "search", "mvvm"]
source_files:
  - "agentic-factory/Features/Sidebar/Views/SidebarView.swift"
  - "agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarMode.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarSectionKind.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarItemModels.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarCatalogBuilder.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarTopBarView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarSearchBarView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarSectionHeader.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarProjectRowView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarConversationRowView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarArchivedGroupView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:navigation.sidebar-command-handling"
  - type: "IMPLEMENTS"
    target: "contract:sidebar.projects-conversations"
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "DEPENDS_ON"
    target: "contract:localization.catalog"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "DEPENDS_ON"
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: `Feature.Sidebar` (`module:feature.sidebar`)

## Responsibility
Implements the adaptive macOS sidebar supporting full expanded mode (`300pt`) and compact icon-only mini-rail mode (`52pt`), dynamic left/right window placement (`SidebarPlacement`), focus-aware search bar (`⌘F`), two-level `Projects` folder tree with filter/sort menu (`Sort by Recent`, `Sort by Name`, `Show Archived`), standalone `Conversations` (`Scratch` sessions), hover quick actions (`•••`, `Pin`, `Archive`, `+`), inline conversation renaming, `Move to Project` promotion, and the footer `Settings` trigger (`⌘,`).

## Key Types
* [`SidebarViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift#L18-L198) — `@MainActor @Observable` state machine conforming to `SidebarCommandHandling`, decoupled from `AppKit` via `WorkspaceSystemIntegrating`.
* [`SidebarCatalogBuilder`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Models/SidebarCatalogBuilder.swift#L16-L189) & [`SidebarItemModels`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Models/SidebarItemModels.swift#L16-L142) — Pure catalog builder, `SidebarProjectItem`, `SidebarConversationItem`, `SidebarProjectFilterState`, `SidebarProjectSortOrder`, and `SidebarRelativeTimeFormatter`.
* [`SidebarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Views/SidebarView.swift#L16-L220) — Switches between expanded layout and compact mini-rail layout.
* Components: [`SidebarProjectRowView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarProjectRowView.swift), [`SidebarConversationRowView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarConversationRowView.swift), [`SidebarTopBarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarTopBarView.swift), [`SidebarSearchBarView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarSearchBarView.swift), [`SidebarSectionHeader`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Sidebar/Components/SidebarSectionHeader.swift).

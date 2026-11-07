---
id: "module:feature.sidebar"
entityType: "Module"
title: "Sidebar Catalog & Navigation"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-07"
superseded_by: null
tags: ["sidebar", "mini-rail", "project-tree", "conversation-list", "search-filter", "archived-group"]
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

# Module: Sidebar Catalog & Navigation (`module:feature.sidebar`)

> Implements the adaptive macOS sidebar supporting expanded (`300pt`) and mini-rail (`52pt`) modes, two-level `Projects` trees, standalone `Scratch` conversations, and search filtering.

## 1. Architectural Responsibility
- Provides the primary `Features` navigation column for switching between project-bound conversations, standalone `Scratch` sessions, and modal `Settings`.
- Synchronizes project and session catalogs with `WorkspaceRuntimeCoordinator`, supporting pinning, archiving, inline renaming, and `Scratch -> Project` promotion.
- Decouples `SidebarViewModel` from `AppKit` file dialogs and Finder actions via the `WorkspaceSystemIntegrating` protocol.

## 2. Key Subsystems & Types
- **`SidebarViewModel`** — `@MainActor @Observable` navigation state machine conforming to `SidebarCommandHandling` (`⌘F` search focus) and managing project/session CRUD actions.
- **`SidebarCatalogBuilder` & `SidebarItemModels`** — Pure projection builder sorting pinned items, filtering search queries, and assembling `SidebarProjectItem` and `SidebarConversationItem` trees.
- **`SidebarView` & `SidebarMode`** — Adaptive container switching smoothly between the `300pt` expanded catalog and `52pt` icon-only mini-rail on `.leading` or `.trailing` edges.
- **`SidebarTopBarView`, `SidebarSearchBarView` & `SidebarSectionHeader`** — Header controls for sidebar collapse, new conversation creation, `⌘F` search input, and project sort/filter menus.
- **`SidebarProjectRowView`, `SidebarConversationRowView` & `SidebarArchivedGroupView`** — Interactive tree rows with hover quick-action slots (`•••`, `Pin`, `Archive`, `+`) and collapsible `Archived (N)` groups.

## 3. Graph Relations
- **Implements / Exposes:** [[con-sidebar-command-handling]], [[con-sidebar-projects-conversations]]
- **Depends On:** [[con-theme-palette]], [[con-localization-catalog]], [[mod-core-components]], [[mod-core-runtime]], [[mod-domain]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

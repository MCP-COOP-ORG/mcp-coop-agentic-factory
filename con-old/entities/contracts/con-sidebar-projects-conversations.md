---
id: "contract:sidebar.projects-conversations"
entityType: "Contract"
title: "Sidebar Projects & Conversations"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-07"
superseded_by: null
tags: ["sidebar-catalog", "project-tree", "scratch-promotion", "inline-rename", "archive-filter"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Sidebar Projects & Conversations (`contract:sidebar.projects-conversations`)

> Governs the two-level Sidebar `Projects` tree, standalone `Scratch` conversations list, `WorkspaceSystemIntegrating` AppKit bridge, inline renaming, and session context menus.

## 1. Scope & Architectural Invariants
- Connects persisted project configurations (`~/.mcp-coop/config/projects/<id>.json`) and session manifests (`~/.mcp-coop/sessions/<sessionID>/manifest.json`) to `SidebarView` and `Settings -> Projects`.
- Abstracts `NSOpenPanel`, `NSWorkspace` Finder reveal, and `NSPasteboard` operations behind `WorkspaceSystemIntegrating` in `Core/System` so `SidebarViewModel` never imports `AppKit`.
- Reuses `SidebarConversationRowView` across project-nested chats and standalone `Scratch` conversations with unified hover quick actions, inline renaming, and context menus.

## 2. Acceptance Criteria
- **`AC-1` (System Integration Boundary):** Encapsulates directory picking, Finder reveal, and clipboard copy inside `@MainActor protocol WorkspaceSystemIntegrating: Sendable`.
- **`AC-2` (Project Registration & Path Deduplication):** Canonicalizes selected folder paths and persists `ProjectResourceConfig`; re-selecting an existing path expands the project without duplicating configs, while deleting a project unlinks only its config JSON.
- **`AC-3` (Two-Level `Projects` Tree vs Standalone `Conversations`):** Renders collapsible project folders containing bound sessions (or a muted empty placeholder) above standalone `Scratch` sessions (`WorkspaceMode.scratch`).
- **`AC-4` (Global Scratch vs In-Project `+` Session Creation):** Provisions a `Scratch` session on `New Conversation` (`⌘N`) and a project-bound session when clicking `+` on a hovered project row.
- **`AC-5` (Session Switching & Deterministic JSONL Replay):** Switches `WorkspaceRuntimeCoordinator` and `AgentKernel` to the selected `sessionID`, updating `lastActiveSessionID` and replaying per-agent history.
- **`AC-6` (Auto-Titling, Relative Time & Hover Actions):** Updates untitled session titles from the first submitted prompt prefix and transitions row trailing accessories from relative time (`now`, `11m`, `4h`) to hover buttons (`•••`, `Pin`, `Archive`).
- **`AC-7` (Conversation Context Menu & `Move to Project`):** Provides `Rename` (inline `TextField`), `Pin / Unpin`, `Mark Unread / Read`, `Copy >`, `Move to Project >` (promoting `Scratch` to project), `Archive / Unarchive`, and `Delete`.
- **`AC-8` (Project Context Menu & Settings Navigation):** Provides `Copy Project Name/Path`, `Project Settings` (opening `SettingsModalView` on `.project(config)`), `Reveal in Finder`, and `Delete Project`.
- **`AC-9` (Reactive Search `⌘F` & Filter Menu):** Filters projects and conversations in real time (auto-expanding matching folders) and supports sorting (`Recent` vs `Name`) and `Show Archived` toggling.
- **`AC-10` (Zero Magic Tokens & Shared Row View):** Centralizes all metrics, symbols, localized strings, and accessibility IDs in `Core` tokens.

## 3. Key Protocols & Domain Types
- **`WorkspaceSystemIntegrating` (`WorkspaceSystemService`)** — Protocol abstracting macOS `NSOpenPanel`, `NSWorkspace`, `NSPasteboard`, and external IDE discovery/launch.
- **`SessionCatalogServing` (`SessionCatalogService`)** — Core runtime service indexing session manifests, conversation histories, and project configurations.
- **`SidebarProjectItem` & `SidebarConversationItem`** — Presentation models driving collapsible project folders, nested/standalone chat rows, and filter predicates.
- **`ProjectResourceConfig`** — Codable domain entity representing a registered project folder in `~/.mcp-coop/config/projects/<id>.json`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-feature-sidebar]], [[mod-feature-detail-settings]], [[mod-app-shell]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

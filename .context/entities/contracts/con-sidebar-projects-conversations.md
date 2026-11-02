---
id: "contract:sidebar.projects-conversations"
entityType: "Contract"
title: "Sidebar Projects Tree, Live Conversations Catalog, System Integration & Context Menus Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swift", "swiftui", "sidebar", "projects", "conversations", "sdd", "jsonl"]
source_files:
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Core/System/WorkspaceSystemService.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/Sidebar/Models/SidebarItemModels.swift"
  - "agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarProjectRowView.swift"
  - "agentic-factory/Features/Sidebar/Components/SidebarConversationRowView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Sidebar Projects & Conversations` (`contract:sidebar.projects-conversations`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-10`), domain/system contracts, and UI state invariants for connecting local project folders (`~/.mcp-coop/config/projects/<id>.json`) and live conversation sessions (`~/.mcp-coop/sessions/<sessionID>/manifest.json`) into the expandable two-level `Projects` tree, standalone `Conversations` (`Scratch`) list, and `SettingsModalView -> Projects` group without `AppKit` leakage into ViewModels or God-file views.

## Specification Acceptance Criteria (`AC-1 .. AC-10`)
* **`AC-1` (System Integration Boundary — `WorkspaceSystemIntegrating`)**: Directory selection (`NSOpenPanel`), Finder reveal (`NSWorkspace`), and clipboard writing (`NSPasteboard`) are abstracted behind `@MainActor protocol WorkspaceSystemIntegrating: Sendable` in `Core/System/WorkspaceSystemService.swift` so `SidebarViewModel` and tests never import `AppKit`.
* **`AC-2` (Project Registration & Path Deduplication)**: Selecting a folder via `+` in `Projects` canonicalizes its path and saves or updates `ProjectResourceConfig` in `~/.mcp-coop/config/projects/<id>.json`; re-selecting an existing canonical path updates `updatedAt` and expands the project without creating duplicate configs, while `deleteProjectConfig(id:)` unlinks the config without deleting user files on disk.
* **`AC-3` (Two-Level `Projects` Tree vs Standalone `Conversations`)**: `Projects` renders collapsible project folders (`📁 <name>`) containing project-bound sessions (or a muted `No conversations yet` placeholder when expanded and empty), whereas `Conversations` renders standalone `Scratch` sessions (`WorkspaceMode.scratch`).
* **`AC-4` (Session Creation: Global `Scratch` vs In-Project `+`)**: Clicking `New Conversation` (`⌘N` or `+` in `Conversations`) provisions an isolated `Scratch` session (cleaning up any abandoned empty `Scratch` session), while clicking `+` on a hovered project row creates a session immediately bound to that project's `WorkspaceAuthority` and expands the folder.
* **`AC-5` (Session Switching & Deterministic `JSONL` Replay)**: Selecting any conversation switches `WorkspaceRuntimeCoordinator` and `AgentKernel` to `sessionID`, updates `AppProfileStore.lastActiveSessionID`, and replays per-agent `ConversationMessage` history (`[MA]`, `[SA-1..3]`, resolving `> 64 KB` blobs via `loadBlobText`) into `WorkspaceViewModel` and `AgentLogsViewModel`.
* **`AC-6` (Auto-Titling on First Prompt, Relative Time & Hover Quick Actions)**: Submitting the first prompt in an untitled session (`isCustomTitle == false`) automatically updates `manifest.title` from the prompt prefix; resting conversation rows display compact relative time (`now`, `11m`, `4h`, `4d`), which transitions on hover to quick-action buttons (`•••` Menu, `Pin`, `Archive`).
* **`AC-7` (Conversation Context Menu & `Move to Project`)**: The conversation menu (`•••` and right-click `.contextMenu`, without `Split`) provides `Rename` (inline `TextField`), `Pin / Unpin` (`⌥⌘P`), `Mark Unread / Read`, `Copy >` (`Conversation Name`, `Conversation ID`, `Project Name`), `Move to Project >` (for `Scratch` sessions, invoking `promoteCurrentScratchSession`), `Archive / Unarchive` (`⌥⌘A`), and destructive `Delete`.
* **`AC-8` (Project Context Menu & `Settings -> Projects` Navigation)**: Hovering a project row reveals `•••` and `+`; the project menu provides `Copy Project Name`, `Copy Project Path`, `Project Settings` (opening `SettingsModalView` directly on `.project(config)` inside the `Projects` group), `Reveal in Finder`, and `Delete Project`.
* **`AC-9` (Reactive Search `⌘F` & Header Filter Menu)**: Typing in `SidebarSearchBarView` filters both projects and conversations (automatically expanding folders with matching nested chats), while the `Projects` header filter menu (`AppSymbols.filter`) controls project sort order (`Recent` vs `Name`) and `Show Archived` visibility.
* **`AC-10` (Zero Magic Tokens & Reusable Row Components)**: All layout metrics, symbols, shortcuts, localized strings (`en` & `ru`), and accessibility identifiers reside in `Core/` token registries, and `SidebarConversationRowView` is reused identically inside both `Projects` and `Conversations`.

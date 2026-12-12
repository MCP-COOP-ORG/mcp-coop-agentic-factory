---
id: "con:presentation-state.sidebar-projects-conversations"
entityType: "Contract"
title: "Sidebar Projects & Conversations Catalog, Accordion & Project Settings Contract"
summary: "Active-pinned single-project accordion, 3-char search auto-expansion, encapsulated project pinning, archive auto-switch, zero-conflict menus, and Project Settings."
layer: "Presentation"
status: "active"
updated_at: "2026-12-12"
tags: ["sidebar-catalog", "accordion-state", "project-settings", "navigation-shortcuts"]
relations: []
---

# Sidebar Projects & Conversations Catalog, Accordion & Project Settings Contract

Active-pinned single-project accordion, 3-char search auto-expansion, encapsulated project pinning, archive auto-switch, zero-conflict menus, and Project Settings.

## 1. Scope & Boundary
- Governs the leading sidebar contract across `ProjectsStore`, `ProjectsActionPort`, `ModalRouter`, `FeatureProjects`, `FeatureSettings`, and `AppComposition` while keeping all disk/Finder/pasteboard I/O behind `@MainActor` struct witnesses and `@concurrent` helpers.

## 2. Contract Guarantees
- **C1 (Tab-Scoped Header & Gesture Isolation):** `ProjectsCatalogWidget` renders search on the left and tab-specific creation (`newFolder` on `.projects`, `newConversation` on `.conversations`) plus the sort/archive menu button (`Hide Archived` / `Show Archived` toggle) on the right; all sidebar action buttons and menus use bare `DSButtonStyle` (`.buttonStyle(.ds(.bare))`, `barIconSize = 14pt`, foreground-only hover to `textPrimary`, `.pointerStyle(.link)`) as sibling `HStack` elements without parent `.onTapGesture` interception and with `10pt` card padding.
- **C2 (Active-Pinned Accordion & 3-Char Auto-Search):** `activeProjectID` stays expanded while browsing other projects; toggling a non-active project collapses the previously browsed non-active project; `searchQuery` activates filtering strictly at `trimmed.count >= 3` and auto-expands all matching projects and matching archive groups.
- **C3 (Encapsulated Project Pinning & Tab-Scoped Sorting):** `isPinned` sessions sort first inside their owning project (`updatedAt` descending) without mutating `updatedAt` or pulling the project upward; `sortOrder` (`.recent` / `.name`) sorts projects on `.projects` (with `activeProjectID` pinned to top in `.recent`) and standalone `Scratch` sessions on `.conversations` (`Pinned`, `Scratch`, `Archived`).
- **C4 (Path Fallback & Default Archive Visibility):** Non-`Scratch` sessions without `projectID` fall back to standardized `projectRootDirectoryPath` matching; `showArchived` defaults to `true` and archive expansion states persist in `ProjectsStore` across tab switches.
- **C5 (Project Deletion Cascade, Archive Auto-Switch & Empty Session Hygiene):** Removing a project deletes both its config and all owned sessions from disk and `ProjectsStore.sessions` without leaking them to `.conversations`; archiving `selectedSessionID` immediately selects the next active session (preferring the same project); unused empty sessions (both `Scratch` and project-scoped) are auto-cleaned on switch and reused instead of creating duplicate empty chats.
- **C6 (Project Settings & `@concurrent` Domain Allowlist):** `WorkbenchModalDestination.settings(.project(id:))` opens `SettingsModalWidget` directly on `ProjectSettingsSectionView` to toggle `isTrusted` and mutate `allowedNetworkDomains` off `@MainActor`.
- **C7 (Customizable Keyboard Command Routing):** `NavigationSearchCommandHandling` (`focusedSceneValue`), `ProjectsStore.adjacentActiveSessionID`, and `WorkbenchSidebarCommands` + `WorkbenchShortcutCommandExecutor` dynamically bind primary and secondary chords across 5 categories and 40 commands from `SettingsStore.keyboardShortcuts` (`KeyboardShortcutConfiguration` persisted in `AppProfileStore`), configurable via `ShortcutsSectionView` and `DSKeyboardShortcutRecorder` with extended macOS reserved-key validation and conflict detection.
- **C8 (Project Trust Escalation & Stale Cancellation):** Adding a newly registered untrusted project via `ProjectsStore` or clicking the sibling warning shield button in `CompactProjectRowView` dispatches `WorkbenchAction.requestProjectTrust` into `WorkbenchEventDispatcher`, enqueueing a single `.projectTrust` escalation in `ModalRouter` guarded by `hasPendingEscalation(id:)` (no duplicate `setProjectTrusted` writes, no re-add modal spam); removing the project or marking it trusted via context menu/`Project Settings` cancels any pending `.projectTrust` escalation via `cancelEscalation(id:)`.

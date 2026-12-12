---
id: "flow:app.sidebar-catalog-and-project-settings"
entityType: "Workflow"
title: "Sidebar Catalog Navigation, Session Lifecycle & Project Settings Workflow"
summary: "End-to-end flow from App menu commands and FeatureProjects/FeatureSettings UI through ProjectsStore/ProjectsActionPort to @concurrent EngineRuntime and PlatformServices."
layer: "Composition"
status: "active"
updated_at: "2026-12-12"
tags: ["sidebar-navigation", "session-lifecycle", "project-settings", "concurrent-ports"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-app]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-projects]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-settings]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-platform-services]]"
  - type: "USES"
    target: "[[con-sidebar-projects-and-conversations]]"
---

# Sidebar Catalog Navigation, Session Lifecycle & Project Settings Workflow

End-to-end flow from App menu commands and FeatureProjects/FeatureSettings UI through ProjectsStore/ProjectsActionPort to @concurrent EngineRuntime and PlatformServices.

## 1. Execution Pipeline
- **Step 1 (Command & Search Dispatch):** `AgenticFactoryApp` (`WorkbenchSidebarCommands`) and `ProjectsCatalogWidget` resolve active chords from `SettingsStore.keyboardShortcuts` (`AppProfileStore`, defaults `⌘F` via `NavigationSearchCommandHandling`, `⌘N`, `⇧⌘N`, `⌥⌘P`, `⌥⌘A`, editable in `ShortcutsSectionView`) and route `>= 3`-character search queries into `ProjectsStore`.
- **Step 2 (Accordion & Encapsulated Projections):** `ProjectsStore` computes `activeProjectID`, recent-first project ordering (keeping `activeProjectID` on top while preserving `updatedAt` on pin), project-encapsulated `isPinned` ordering, and standalone `Conversations` slices with `DSAnimation.panelSpring` / `DSAnimation.listReorder`.
- **Step 3 (Session Lifecycle & Archive Switch):** Selecting a session clears `isUnread` and syncs `AgentKernel` via `onSessionSelected`; archiving `selectedSessionID` auto-selects the next active session (same project preferred); creating sessions passes `autoCleanEmptyScratchSessions`.
- **Step 4 (Project Actions, Trust Escalation & Finder/Pasteboard):** `CompactProjectRowView` and `SessionTreeRowView` dispatch `copyToPasteboard` and `revealProjectInFinder` through `ProjectsActionPort` to `WorkspaceSystemService`; adding a new untrusted project via `ProjectsStore` (`onProjectAddedUntrusted`) or clicking the sibling warning shield button dispatches `WorkbenchAction.requestProjectTrust` into `WorkbenchEventDispatcher`, queuing a single `.projectTrust` escalation in `ModalRouter` (`WorkbenchModalHostModifier`) guarded by `hasPendingEscalation(id:)`.
- **Step 5 (`Project Settings` Deep-Link & `@concurrent` Domains/Delegation Depth):** Selecting `Project Settings` presents `WorkbenchModalDestination.settings(.project(id: project.id))` via `WorkbenchModalHostModifier`, where `SettingsModalWidget` renders `ProjectSettingsSectionView` to update `isTrusted`, `allowedNetworkDomains`, and `maxDelegationDepth` (`0...3`, default `1`) via `@concurrent` helpers in `LiveProjectsAndSettingsPorts`.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Main-Thread Blocking & Atomic Sync):** Catalog loads, manifest writes, and `allowedNetworkDomains` updates execute off `@MainActor`; errors surface in `ProjectsStore.lastErrorMessage` (`DSBanner`) without corrupting selection state.
- **G2 (Strict Hexagonal Isolation):** Neither `FeatureProjects`, `FeatureSettings`, nor `PresentationState` imports `AppKit` or `Engine*`; all cross-layer actions traverse `ProjectsActionPort` and `ModalRouter`.
- **G3 (Project Trust Escalation Consistency):** Re-adding an existing project never re-triggers `.projectTrust`, duplicate `.requestProjectTrust` dispatches execute `setProjectTrusted` at most once, and `removeProject` (`onProjectRemoved`) or external `setProjectTrusted(true)` (`onProjectTrusted`) cancels any queued `.projectTrust` escalation via `cancelEscalation(id:)`.

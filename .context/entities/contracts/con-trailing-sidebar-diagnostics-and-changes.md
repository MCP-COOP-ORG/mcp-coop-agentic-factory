---
id: "con:presentation-state.trailing-sidebar-diagnostics-changes"
entityType: "Contract"
title: "Trailing Sidebar Logs, Changes & Artifacts Interaction Contract"
summary: "Unified trailing-sidebar rhythm: chromeless icon quick-filters, dropdown sort/actor menus, destructive confirmations, flat A/M/D changes with Commit/Push, and auto-refresh."
layer: "Presentation"
status: "active"
updated_at: "2026-11-19"
tags: ["trailing-sidebar", "icon-filters", "destructive-confirm"]
relations: []
---
# Trailing Sidebar Logs, Changes & Artifacts Interaction Contract

Unified trailing-sidebar rhythm: chromeless icon quick-filters, dropdown sort/actor menus, destructive confirmations, flat A/M/D changes with Commit/Push, and auto-refresh.

## 1. Scope & Boundary
- Governs the three trailing-sidebar tabs (`Logs`, `Changes`, `Artifacts`) mounted inside `WorkbenchShell`'s trailing `TabbedCardContainer` (`innerHorizontalPadding`/`innerVerticalPadding = TabbedCardMetrics.bodyPadding`, zero `2pt` header dividers).
- Enforces shared `DesignSystem` primitives (`DSIconFilterBar`, `DSIconMenuButton`, `DSMenuOptionButton`, `DSDestructiveConfirmIconButton`, `DSFileNameLabel`) with zero sorting or Git logic inside SwiftUI views.

## 2. Contract Guarantees
- **C1 (Unified Chromeless Header Rhythm):** All three tabs render a flat `DSIconFilterBar` on the left (neutral All icon blue on hover/active; semantic colored icons for log levels and `A`/`M`/`D` badges) and `.chromeless` `DSIconMenuButton` / `DSIconButton` actions on the right (`24pt` slots, `14pt` bar icons, `2pt` trailing scroll clearance).
- **C2 (Mandatory Destructive Confirmation):** Every destructive action (`Revert All`, `Revert File`, `Delete Artifact`, `Clear Logs`) uses `DSDestructiveConfirmIconButton` (`tone: .danger`) opening a `DSPopoverContainer` confirmation before mutating state or disk; header Clear/Revert All controls hide when the underlying list is empty.
- **C3 (Flat Changes & Commit/Push Flow):** `SourceControlChangesWidget` renders a flat file list with `A`/`M`/`D` status icons, orange-highlighted extensions, colored `+N / -M` deltas, full relative path on hover, a top `Uncommitted (N)` header with green `Commit` popover (`@concurrent` `git add -A && commit`), and a bottom-pinned `200pt` `Unpushed Commits (N)` scroll section with yellow `Push` shown only when unpushed commits exist.
- **C4 (Store-Owned Projections & Auto-Refresh):** Filtering and sorting (`DiagnosticsArtifactSortOrder`, `selectedArtifactActorFilter`, `SourceControlSortOrder`) live exclusively in `DiagnosticsStore` and `SourceControlStore`; `Changes` and `Artifacts` auto-refresh on tab appearance and window key-focus return via SwiftUI `controlActiveState` without `AppKit` imports.

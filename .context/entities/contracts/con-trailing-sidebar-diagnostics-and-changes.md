---
id: "con:presentation-state.trailing-sidebar-diagnostics-changes"
entityType: "Contract"
title: "Trailing Sidebar Logs, Changes & Artifacts Interaction Contract"
summary: "Unified trailing-sidebar rhythm: chromeless icon quick-filters, dropdown sort/actor menus, destructive confirmations, flat A/M/D changes with Commit/Push, and auto-refresh."
layer: "Presentation"
status: "active"
updated_at: "2026-12-09"
tags: ["trailing-sidebar", "icon-filters", "destructive-confirm"]
relations: []
---
# Trailing Sidebar Logs, Changes & Artifacts Interaction Contract

Unified trailing-sidebar rhythm: chromeless icon quick-filters, dropdown sort/actor menus, destructive confirmations, flat A/M/D changes with Commit/Push, and auto-refresh.

## 1. Scope & Boundary
- Governs the three trailing-sidebar tabs (`Logs`, `Changes`, `Artifacts`) mounted inside `WorkbenchShell`'s trailing `TabbedCardContainer` (`innerHorizontalPadding`/`innerVerticalPadding = TabbedCardMetrics.bodyPadding`, zero `2pt` header dividers).
- Enforces shared `DesignSystem` primitives (`DSIconFilterBar`, `DSMenuOptionButton`, `DSDestructiveConfirmIconButton`, `DSFileNameLabel`, `DSButtonStyle`) with zero sorting or Git logic inside SwiftUI views.

## 2. Contract Guarantees
- **C1 (Unified Chromeless Header Rhythm):** All three tabs render a flat `DSIconFilterBar` on the left (neutral All icon blue on hover/active; semantic colored icons for log levels and `A`/`M`/`D` badges) and bare `DSButtonStyle` (`.buttonStyle(.ds(.bare))`) actions on the right (`24pt` slots, `14pt` bar icons, `2pt` trailing scroll clearance).
- **C2 (Mandatory Destructive Confirmation):** Every destructive action (`Revert All`, `Revert File`, `Delete Artifact`, `Clear Logs`) uses `DSDestructiveConfirmIconButton` (`tone: .danger`) opening a `DSPopoverContainer` confirmation before mutating state or disk; header Clear/Revert All controls hide when the underlying list is empty.
- **C3 (Flat Changes & Commit/Push Flow):** `SourceControlChangesWidget` renders a flat file list with `A`/`M`/`D` status icons, orange-highlighted extensions, colored `+N / -M` deltas, full relative path on hover, a top `Uncommitted (N)` header with green `Commit` popover (`@concurrent` `git add -A && commit`), and a bottom-pinned `200pt` `Unpushed Commits (N)` scroll section with yellow `Push` shown only when unpushed commits exist.
- **C4 (Store-Owned Projections & Auto-Refresh):** Filtering and sorting (`DiagnosticsLogFilterKind`, `DiagnosticsLogSortOrder`, `DiagnosticsArtifactSortOrder`, `selectedArtifactActorFilter`, `SourceControlSortOrder`) live exclusively in `DiagnosticsStore` and `SourceControlStore`; `Changes` and `Artifacts` auto-refresh on tab appearance and window key-focus return via SwiftUI `controlActiveState` without `AppKit` imports.
- **C5 (Unified 5-Kind Activity & Security Log Feed):** `AgentActivityLogger` enforces 4-level user-facing activity semantics (`info`, `warning`, `error`, `success`) and persists `Clear Logs` via `AgentSessionManifest.logsClearedAt` without mutating append-only `events-*.jsonl`, while `SecurityAuditEvent` remains separated in `Domain` and `security-audit.jsonl`. `DiagnosticsStore` projects both into a single `filteredLogFeedItems` stream with 5-kind `DSIconFilterBar` (`success`, `info`, `warning`, `error`, `security`), actor filtering, and store-driven `DiagnosticsLogSortOrder` (`newest`, `oldest`, `severity`, `actor`) rendered in `DiagnosticsLogsWidget`.
- **C6 (Centralized Error Normalization & Lazy Handoff Envelope Loading):** Every `PresentationState` store accepts an injected `PresentationErrorFormatter` wired in `AppComposition` to `AppStrings.domainErrorMessage(_:manager:)` preventing raw `OSStatus` or service dumps from leaking into UI banners, while `DiagnosticsActionPort.loadFullHandoffEnvelope` lazily hydrates full `HandoffEnvelope` bodies from `SessionHandoffBlackboard` off `@MainActor`.

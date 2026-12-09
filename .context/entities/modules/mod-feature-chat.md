---
id: "mod:feature-chat"
entityType: "Module"
title: "Feature Chat"
summary: "Conveyor messenger chat timeline with Telegram-style bubbles, collapsible squad plan roster bar, #H-N handoff chips/popovers, FIFO prompt queue, and prompt composer."
layer: "Features"
status: "active"
updated_at: "2026-12-09"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["chat-timeline", "prompt-composer", "interactive-cards"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-feature-chat-composer]]"
  - type: "CONTAINS"
    target: "[[mod-feature-chat-timeline]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "USES"
    target: "[[con-group-chat-timeline-and-operations]]"
---
# Feature Chat

Conveyor messenger chat timeline with Telegram-style bubbles, collapsible squad plan roster bar, clickable `#H-N` handoff chips and lazy-loaded envelope popovers, FIFO prompt queue, and always-active prompt composer.

## 1. Architectural Role
- Renders the multi-agent chronological conveyor chat feed (`ChatTimelineWidget`, `ChatOperationsStripView`, `ChatSquadPlanRosterBarView`, `ChatHandoffEnvelopePopoverView`, `ChatAgentTurnBubbleView`, `ChatUserTurnBubbleView`) with append-only segments, collapsible `SquadPlanRoster` progress bar, clickable `#H-N` chips opening `DSPopoverContainer` handoff passports, FIFO prompt queue cards, and a leading-gutter anchor rail.
- Provides the always-active `PromptComposerWidget` backed by `PromptNativeTextEditor`, non-activating `NSPanel` `/` and `@` cascading menus, `PromptComposerAttachmentStripView`, separate Stop and Queue controls, and an injected leading control accessory.

## 2. Hard Invariants & Boundaries
- Consumes `ChatSessionStore`, `DiagnosticsStore` (lazy `loadHandoffEnvelopeIfNeeded`), and `PromptComposerStore` over `DesignSystem`; encapsulates `internal import AppKit` strictly in editor/clipboard helpers, never importing `Engine*`, `SourceControlStore`, or `FeatureSourceControl`.
- Restricts file/image drag-and-drop exclusively to `PromptComposerWidget` and keeps dropped/pasted items as drafts until `submitCurrentPrompt`.

## 3. State & Data Rules
- Delegates all prompt submissions, cancellations, undo rollbacks, and autocomplete queries through store action ports.
- Gates `.turbo` in `Local Permissions` on `isMicroVMReady` and reads lightweight `activeHandoffChips` / `activeSquadPlanRoster` from `ChatSessionStore`.

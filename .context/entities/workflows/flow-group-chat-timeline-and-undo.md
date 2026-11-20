---
id: "flow:app.group-chat-timeline-and-undo"
entityType: "Workflow"
title: "Group Chat Timeline, Operations Telemetry, Floating Overlay & Undo Workflow"
summary: "End-to-end flow for the central group chat feed: multi-agent event projection, live operations telemetry, floating /grill-me /learn /plan overlay, safe-default undo with composer draft restore, and leading-gutter anchor rail navigation."
layer: "Composition"
status: "active"
updated_at: "2026-11-20"
tags: ["group-chat-timeline", "operations-telemetry", "checkpoint-undo", "anchor-rail"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-design-system]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-chat]]"
  - type: "USES"
    target: "[[con-group-chat-timeline-and-operations]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# Group Chat Timeline, Operations Telemetry, Floating Overlay & Undo Workflow

End-to-end flow for the central group chat feed: multi-agent event projection, live operations telemetry, floating `/grill-me`/`/learn`/`/plan` overlay, safe-default undo with composer draft restore, and leading-gutter anchor rail navigation.

## 1. Execution Pipeline
- **Step 1 (Multi-Agent Projection & JSONL Telemetry in `EngineRuntime` / `EngineSandbox`):** `SessionCatalogService` projects chronological `ConversationMessage` turns and `ConversationAgentStepItem` operations across `[MA]` and delegated `[SA-1..3]` with `actorTag`, `actorRoleTitle`, `startedAt`, `completedAt`, `durationMilliseconds`, `diffStat`, and `interactiveOutcome` persisted losslessly via `JSONLSessionEventStore`.
- **Step 2 (Live Streaming & Store Coordination in `AppComposition` / `PresentationState`):** `RuntimeEventStreamBinder` and `LiveChatAndComposerPorts` hydrate `ChatSessionStore` (`messages`, `liveStreamingSteps`, `activeInteractiveOverlay`) and wire `@concurrent` `revealInFinder`, `openLiveBrowser`, and `restoreDraftAfterUndo` into `ChatSessionActionPort`.
- **Step 3 (Group Timeline Rendering in `FeatureChat`):** `ChatTimelineWidget` renders `ChatUserTurnBubbleView`, `ChatOperationsStripView`, and `ChatAgentTurnBubbleView` inside a scroll-edge-faded feed with trailing macOS scrollbar clearance and viewport visibility tracking (`activeVisibleUserMessageID`).
- **Step 4 (Bottom Floating Interactive Resolution):** `ChatInteractiveOverlayView` floats above the timeline bottom without blocking scroll, lets the user minimize or complete `/grill-me`, `/learn`, or `/plan`, and records only compact `ConversationInteractiveOutcome` summaries back into the feed.
- **Step 5 (Safe-Default Undo & Leading-Gutter Anchor Jump):** Confirming the anchored `DSDestructiveConfirmIconButton` popover (with `revertFileChanges` defaulting to `false`) rolls back the ledger and restores prompt text, attachments, and `@`-mentions into `PromptComposerStore`; clicking dots or 10-item folded bars in `ChatPromptAnchorRailView` (`TabbedCardContainer.leadingGutter`) dispatches `scrollRequestNonce` to `ChatTimelineWidget`.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Silent File Loss on Undo):** `ConversationUndoConfirmationState.revertFileChanges` defaults to `false` in both domain initialization and popover open hooks; workspace files revert only when explicitly opted in by the user.
- **G2 (Backwards-Compatible Telemetry Replay):** All new `actorTag`, timestamp, and `interactiveOutcome` fields decode via `decodeIfPresent` with `.mainAgent` / `nil` defaults so historical JSONL sessions open cleanly without migration.
- **G3 (Non-Blocking Main Thread & Live Localization):** Finder reveal, rollback I/O, and file reverts run off `@MainActor` inside `@concurrent` helpers; `Equatable` timeline rows compare `languageManager.resolvedLanguageCode` for instant EN/RU switching.

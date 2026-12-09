---
id: "flow:app.group-chat-timeline-and-undo"
entityType: "Workflow"
title: "Group Chat Timeline, Operations Telemetry, Floating Overlay & Undo Workflow"
summary: "End-to-end flow for the central group chat feed: multi-agent event projection, live operations telemetry, floating /grill-me /learn /plan overlay, safe-default undo with composer draft restore, and leading-gutter anchor rail navigation."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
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

End-to-end flow for the central conveyor messenger feed: multi-agent event projection, centered Thinking and operations telemetry, non-blocking FIFO prompt queue with pause/steer, persisted centered error cards, floating `/grill-me`/`/learn`/`/plan` overlay, safe-default undo, and leading-gutter anchor rail navigation.

## 1. Execution Pipeline
- **Step 1 (Multi-Agent Projection, Thinking Signals & JSONL Persistence in `EngineRuntime` / `EngineSandbox`):** `SessionCatalogService` projects chronological `ConversationMessage` turns (including `.systemStatus` error cards and user `deliveryStatus`) and `ConversationAgentStepItem` operations across `Coordinator` and child specialist agents with `.turnFailedOrCancelled` persisted losslessly via `JSONLSessionEventStore`; LLM waiting phases emit actor `Thinking` signals.
- **Step 2 (Conveyor Live State & FIFO Queue Coordination in `AppComposition` / `PresentationState`):** `RuntimeEventStreamBinder` and `LiveChatAndComposerPorts` hydrate per-session `ChatSessionStore` buffers (`queuedPrompts`, `isQueuePaused`, `thinkingActorsByCode`, `liveStreamingSteps`, `activeInteractiveOverlay`) and wire `@concurrent` `revealInFinder`, `openLiveBrowser`, `restoreDraftAfterUndo`, `restoreQueuedDraft`, and failure persistence into `ChatSessionActionPort`.
- **Step 3 (Conveyor Messenger Rendering in `FeatureChat`):** `ChatTimelineWidget` renders grouped Telegram-style `ChatUserTurnBubbleView` (with `DSMessageStatusGlyph`) and `ChatAgentTurnBubbleView` (with circular `DSAgentAvatar`), followed by streaming agent output, centered bottom `ChatConveyorCenterPillView` / `ChatOperationsStripView` (`Thinking` + active parallel steps), and inline `ChatQueuedPromptBubbleView` items.
- **Step 4 (Queue Steering, Pause Recovery & Interactive Overlay):** Users submit prompts without blocking via `PromptComposerWidget` (separate `Stop` and `Queue` buttons), edit/delete/interrupt queued prompts, recover from paused errors via centered `Retry / Resume queue / Clear queue`, and resolve `/grill-me`, `/learn`, or `/plan` in `ChatInteractiveOverlayView`.
- **Step 5 (Safe-Default Undo & Leading-Gutter Anchor Jump):** Confirming the anchored `DSDestructiveConfirmIconButton` popover (with `revertFileChanges` defaulting to `false`) rolls back the ledger and restores prompt text, attachments, and `@`-mentions into `PromptComposerStore`; clicking dots or 10-item folded bars in `ChatPromptAnchorRailView` (`TabbedCardContainer.leadingGutter`) dispatches `scrollRequestNonce` to `ChatTimelineWidget`.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Silent File Loss on Undo & Safe Queue Pause):** `ConversationUndoConfirmationState.revertFileChanges` defaults to `false`; turn errors or `Stop` pause non-empty queues (`isQueuePaused = true`) rather than silently dropping or blind-firing subsequent prompts.
- **G2 (Backwards-Compatible Telemetry Replay):** All new `deliveryStatus`, `turnError`, `reasoningSummary`, `actorTag`, timestamp, and `interactiveOutcome` fields decode via `decodeIfPresent` with safe defaults so historical JSONL sessions open cleanly without migration.
- **G3 (Non-Blocking Main Thread & Live Localization):** Finder reveal, rollback I/O, failure persistence, and file reverts run off `@MainActor` inside `@concurrent` helpers; `Equatable` timeline rows compare `languageManager.resolvedLanguageCode` for instant EN/RU switching.

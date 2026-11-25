---
id: "con:presentation-state.group-chat-timeline-operations"
entityType: "Contract"
title: "Group Chat Interactive Timeline, Operations Telemetry & Anchor Rail Contract"
summary: "Defines the multi-agent group chat feed: non-truncating agent bubbles, adaptive user bubbles, safe-default undo popover with draft restore, live operations telemetry, floating interactive overlay, and leading-gutter anchor rail."
layer: "Presentation"
status: "active"
updated_at: "2026-11-25"
tags: ["group-chat-timeline", "operations-telemetry", "anchor-rail", "interactive-overlay"]
relations: []
---
# Group Chat Interactive Timeline, Operations Telemetry & Anchor Rail Contract

Defines the multi-agent conveyor messenger feed: Telegram-style adaptive bubbles with circular avatars, centered Thinking/operations/error pills, non-blocking FIFO prompt queue with steer/pause controls, prompt delivery status glyphs, safe-default undo popover, floating interactive overlay, and leading-gutter anchor rail.

## 1. Scope & Boundary
- Governs the central `Chat` tab rendered by `FeatureChat/Timeline` (`8` cohesive views) and `FeatureChat/Composer` over `ChatSessionStore`, `PromptComposerStore`, `DesignSystem`, and `Domain` models, mounted inside `WorkbenchRootView`'s center `TabbedCardContainer`.
- Enforces strict UI/Engine decoupling: `FeatureChat` never imports `Engine*`, `PlatformServices`, or `FeatureSourceControl`, delegating Finder reveal, Live Browser launch, undo rollback, queue draft restoration, and error persistence exclusively through `ChatSessionActionPort`.

## 2. Contract Guarantees
- **C1 (Telegram-Style Adaptive Agent Bubbles, Circular Avatars & Task Rating):** Agent messages (`MA`, `SA1..3`, custom roles) render left-aligned with circular pulsing `DSAgentAvatar`, consecutive-message grouping, adaptive width (content-hugging for short replies, expanding up to `86%` for long Markdown/code/tables) and unconstrained vertical height, copyable code cards, scrollable `/compact` summaries, corner timestamp, and a left-aligned footer with full-message copy and toggleable `DSAgentTaskRatingBar` (👍/👎 persisted via `.agentTurnRated`).
- **C2 (Adaptive User Bubbles, Delivery Status Glyphs & Zero-Jump Hover Bar):** User prompts align right up to `72%` width (`4`-line limit with soft bottom gradient fade in compact mode, expanding on click), highlighting `@`-mentions inline, exposing Finder/Copy context menus on chips, and displaying lifecycle `DSMessageStatusGlyph` (`queued`, `inProgress`, `completed`, `failed`, `cancelled`) beside the corner timestamp; a fixed-height hover bar fades in without layout jumps.
- **C3 (Safe-Default Undo Popover & Draft Restoration):** Reverting a turn opens `DSDestructiveConfirmIconButton<ExtraContent>` anchored to the user bubble's hover bar with a `revertFileChanges` checkbox that ALWAYS resets to `false` on popover open; confirming truncates history from that turn onward, optionally reverts workspace files, and restores the original prompt, attachments, and `@`-mentions into `PromptComposerStore`.
- **C4 (Centered Conveyor Operations, Thinking Pills & Persisted Error Cards):** Model waiting phases (`Thinking` with optional expandable reasoning), parallel agent operations, and `.turnFailedOrCancelled` error/stop cards render centered in the timeline via `DSCenteredStatusPill`. When an agent emits a bubble, remaining active operations stay anchored below it (conveyor ordering); completed steps auto-collapse into centered `N operations · Xs` summaries with expandable logs, `+N / -M` diff stats, Live Browser launch, and file context menus persisted in `events-*.jsonl`.
- **C5 (Always-Active Composer, Per-Session FIFO Queue & Pause/Steer Controls):** Prompt input never locks during active turns; `PromptComposerControlBarView` renders separate `Stop` and `Queue` buttons while `isTurnInFlight == true`. Queued prompts appear inline with `Edit`, `Remove`, and `Run now` (cancel current + immediately run) actions; errors or `Stop` pause a non-empty queue and surface centered `Retry / Resume queue / Clear queue` recovery controls.
- **C6 (Non-Blocking Bottom Floating Interactive Overlay & Compact Outcomes):** `/grill-me`, `/learn`, and `/plan` confirmations render in a bottom floating card over the chat without dimming or blocking scroll above, with a collapse-to-strip toggle; completed interactions record compact `ConversationInteractiveOutcome` summaries (`grillSummary` table, `learnDecision`, `planConfirmed`) in the feed without bloating LLM context.
- **C7 (Leading-Gutter Dynamic Anchor Rail & Subagent Conveyor Isolation):** User prompt navigation mounts in `TabbedCardContainer.leadingGutter` (`10pt` strip) via pure `nonisolated` `ChatAnchorRailFoldEngine`; subagent responses clear only that subagent's thinking pill without resetting active main-agent streaming/operations, and unified history excludes internal subagent delegation briefs while preserving backward-compatible `decodeIfPresent` JSONL replay.

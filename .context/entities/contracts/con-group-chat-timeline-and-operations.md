---
id: "con:presentation-state.group-chat-timeline-operations"
entityType: "Contract"
title: "Group Chat Interactive Timeline, Operations Telemetry & Anchor Rail Contract"
summary: "Defines the multi-agent group chat feed: non-truncating agent bubbles, adaptive user bubbles, safe-default undo popover with draft restore, live operations telemetry, floating interactive overlay, and leading-gutter anchor rail."
layer: "Presentation"
status: "active"
updated_at: "2026-11-20"
tags: ["group-chat-timeline", "operations-telemetry", "anchor-rail", "interactive-overlay"]
relations: []
---
# Group Chat Interactive Timeline, Operations Telemetry & Anchor Rail Contract

Defines the multi-agent group chat feed: non-truncating agent bubbles, adaptive user bubbles, safe-default undo popover with draft restore, live operations telemetry, floating interactive overlay, and leading-gutter anchor rail.

## 1. Scope & Boundary
- Governs the central `Chat` tab rendered by `FeatureChat/Timeline` (`6` cohesive views) over `ChatSessionStore`, `PromptComposerStore`, `DesignSystem`, and `Domain` models, mounted inside `WorkbenchRootView`'s center `TabbedCardContainer`.
- Enforces strict UI/Engine decoupling: `FeatureChat` never imports `Engine*`, `PlatformServices`, or `FeatureSourceControl`, delegating Finder reveal, Live Browser launch, undo rollback, and composer draft restoration exclusively through `ChatSessionActionPort`.

## 2. Contract Guarantees
- **C1 (Full-Width, Non-Truncating Group Agent Bubbles & Task Rating):** Every agent message (`[MA]`, `[SA-1..3]`, custom roles) renders at `100%` width and unconstrained vertical height with `DSAgentBadge` + optional role header, inline-preserving Markdown formatting, copyable code cards, scrollable Markdown `/compact` summaries, and a left-aligned footer matching sidebar `.chromeless` icon rhythm (`DSControlMetrics.barIconSize`): full-message copy, toggleable per-agent task quality vote (`DSAgentTaskRatingBar` 👍/👎 with active filled + semantic highlight persisted via `.agentTurnRated` in `events-*.jsonl`), and localized relative time.
- **C2 (Adaptive User Bubbles & Zero-Jump Hover Bar):** User prompts align right at `50%` width in compact mode (`4`-line limit with soft bottom gradient fade) and expand to `80%` width on click anywhere on the card, highlighting `@`-mentions inline and exposing Finder/Copy context menus on attachment and mention chips; a fixed-height hover bar fades in without vertical layout jumps.
- **C3 (Safe-Default Undo Popover & Draft Restoration):** Reverting a turn opens `DSDestructiveConfirmIconButton<ExtraContent>` anchored to the user bubble's hover bar with a `revertFileChanges` checkbox that ALWAYS resets to `false` on popover open; confirming truncates history from that turn onward, optionally reverts workspace files, and restores the original prompt, attachments, and `@`-mentions into `PromptComposerStore`.
- **C4 (Separate Operations Strip & JSONL Step Telemetry):** Tool, command, and external hook steps render above the agent bubble as live sequential pills (agent mini-badge, semantic icon, progress indicator, live elapsed timer) and auto-collapse into a `N operations · Xs` summary after completion; each step expands individually with scrollable output, `+N / -M` diff stats, Live Browser launch, and file context menus while persisting `actorTag`, `startedAt`, `completedAt`, `durationMilliseconds`, `status`, and `diffStat` in `events-*.jsonl`.
- **C5 (Non-Blocking Bottom Floating Interactive Overlay & Compact Outcomes):** `/grill-me`, `/learn`, and `/plan` confirmations render in a bottom floating card over the chat without dimming or blocking scroll above, with a collapse-to-strip toggle; completed interactions record compact `ConversationInteractiveOutcome` summaries (`grillSummary` table, `learnDecision`, `planConfirmed`) in the feed without bloating LLM context.
- **C6 (Leading-Gutter Dynamic Anchor Rail):** User prompt navigation mounts in `TabbedCardContainer.leadingGutter` (`10pt` strip between outer card border and inner stroke) and delegates folding to pure `nonisolated` `ChatAnchorRailFoldEngine` (sliding window of dots around the active visible prompt, distant prompts folded into 10-item vertical bars that jump to the group's first prompt and recenter the window).
- **C7 (Live Per-Actor Progress, Auto-Scroll & Subagent Delegation Filtering):** Active turns render a live progress row (`DSActivityRing`, active slot/step, `TimelineView` elapsed timer, and per-actor `ChatLiveActorActivity` rows for subagent tools/fallbacks/errors) with automatic scroll to `latestAutoScrollAnchor`; unified group history (`loadUnifiedGroupConversationHistory` and `applySessionEvent`) excludes internal subagent delegation `.userPromptSubmitted` briefs while keeping them in per-agent LLM context.

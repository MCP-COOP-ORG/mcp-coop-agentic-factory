---
id: "mod:feature-chat.timeline"
entityType: "Module"
title: "FeatureChat — Timeline"
summary: "Conveyor chat timeline with elevated Telegram-style bubbles, editorial Markdown rendering, smooth 0.48s scroll-to-bottom, and leading-gutter 16-bucket anchor rail with tailless hover previews."
layer: "Features"
status: "active"
updated_at: "2026-11-30"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["chat-timeline", "anchor-rail", "conveyor-feed"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatAgentTurnBubbleView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatConveyorCenterPillView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatHandoffEnvelopePopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatInteractiveOverlayView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatOperationsStripView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatPromptAnchorRailView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatQueuedPromptBubbleView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatSquadPlanRosterBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineScrollSpy.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineSections.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineWidget+Blocks.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatUserTurnBubbleView.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/ChatTimelineViewTests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureChat — Timeline

Conveyor chat timeline with elevated Telegram-style bubbles, editorial Markdown rendering, smooth 0.48s scroll-to-bottom, and leading-gutter 16-bucket anchor rail with tailless hover previews.

## 1. Architectural Role
- Renders the multi-agent chronological conveyor feed (`ChatTimelineWidget`, `ChatTimelineWidget+Blocks`, `ChatUserTurnBubbleView`, `ChatAgentTurnBubbleView`, `ChatQueuedPromptBubbleView`, `ChatOperationsStripView`, `ChatConveyorCenterPillView`, `ChatInteractiveOverlayView`) using unified `DSMarkdownBlocksView`, `.dsChatBubbleElevation(in:)`, always-visible user `Copy`/`Undo` actions, and a floating bare `.l` scroll-to-bottom button (`arrow.down.circle`).
- Provides compact leading-gutter anchor navigation (`ChatPromptAnchorRailView` + pure `ChatTimelineScrollSpy`) with 16-turn folded vertical capsules, tailless side `DSPopoverContainer(surface: .floatingGlass())` hover previews (2-line dot preview with counter/clock time; scrollable clickable turn list for folded groups), and stabilized `0.48s` smooth scrolling.

## 2. Hard Invariants & Boundaries
- Consumes `ChatSessionStore`, `DesignSystem`, and `Domain` exclusively; never imports `Engine*`, `PlatformServices`, `FeatureSourceControl`, or `AppKit` (except clipboard delegation via `ChatPasteboard`).
- Renders anchor hover previews strictly via SwiftUI `.overlay` with `DSPopoverContainer(surface: .floatingGlass())` — never `NSPopover`/`.popover` — so clicks and composer focus are never intercepted.

## 3. State & Data Rules
- Keeps scroll-spy visible spans in non-observable `ChatScrollSpyStorage` to avoid per-frame SwiftUI body invalidation; delegates scroll requests, undo rollbacks, turn ratings, and queue recovery through `ChatSessionStore` action ports.

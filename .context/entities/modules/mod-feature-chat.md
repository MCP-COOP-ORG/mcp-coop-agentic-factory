---
id: "mod:feature-chat"
entityType: "Module"
title: "Feature Chat"
summary: "Conveyor messenger chat timeline (8 SRP views with Telegram-style bubbles, circular agent avatars, centered Thinking/operations conveyor, FIFO prompt queue, floating overlay, anchor rail) and always-active prompt composer."
layer: "Features"
status: "active"
updated_at: "2026-11-28"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["chat-timeline", "prompt-composer", "interactive-cards"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptAutocompletePaletteView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerAttachmentStripView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerDropHelper.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptNativeTextEditor.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatAgentTurnBubbleView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatConveyorCenterPillView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatInteractiveOverlayView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatOperationsStripView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatPromptAnchorRailView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatQueuedPromptBubbleView.swift"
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
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "USES"
    target: "[[con-group-chat-timeline-and-operations]]"
---
# Feature Chat

Conveyor messenger chat timeline (8 SRP views with Telegram-style bubbles, circular agent avatars, centered Thinking/operations conveyor, FIFO prompt queue, floating overlay, anchor rail) and always-active prompt composer.

## 1. Architectural Role
- Renders the multi-agent chronological conveyor chat feed (`ChatTimelineWidget`, `ChatTimelineWidget+Blocks`, `ChatUserTurnBubbleView`, `ChatAgentTurnBubbleView`, `ChatOperationsStripView`, `ChatConveyorCenterPillView`, `ChatQueuedPromptBubbleView`, `ChatInteractiveOverlayView`, `ChatPromptAnchorRailView`) with append-only `text -> steps -> text` segments, tail-pinned `Thinking`, grouped adaptive bubbles (72% user / 86% agent), circular pulsing `DSAgentAvatar` badges, FIFO prompt queue cards, safe-default undo popovers, bottom floating interactive cards, and a leading-gutter anchor rail.
- Provides the always-active `PromptComposerWidget` backed by `PromptNativeTextEditor` (scrollable `NSTextView` with real UTF-16 caret, keyboard interception, `Cmd+V` image/file paste vs plain-text path paste, and AppKit drop routing), non-activating `NSPanel` `/` and `@` cascading menus, `PromptComposerAttachmentStripView` (scrollable inline thumbnails, document icons, hover path tooltips, hover `×` remove, and `@`-mentions right of the paperclip), `DSButtonStyle.bare` trailing controls, separate Stop and Queue controls during active turns, dismissible Read-Only chip, voice auto-stop, and injected `LeadingControlAccessory`.

## 2. Hard Invariants & Boundaries
- Consumes ChatSessionStore and PromptComposerStore over DesignSystem; encapsulates `internal import AppKit` strictly in `PromptNativeTextEditor`, `PromptComposerDropHelper`, and clipboard helpers, never importing Engine*, SourceControlStore, or FeatureSourceControl.
- Restricts file/image drag-and-drop exclusively to `PromptComposerWidget` and keeps dropped/pasted items as drafts until `submitCurrentPrompt`.

## 3. State & Data Rules
- Delegates all prompt submissions, cancellations, undo rollbacks, and autocomplete queries through store action ports.
- Gates `.turbo` in the 3-mode `Local Permissions` popover (`Request Review / Default / Turbo`) on `isMicroVMReady`: clicking gated `.turbo` keeps fail-closed mode and routes via `ModalRouter` to `.settings(.general)` for 1-click Micro-VM setup; removing the image automatically downgrades `.turbo -> .defaultMode`.

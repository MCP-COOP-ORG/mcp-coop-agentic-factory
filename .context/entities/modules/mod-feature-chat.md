---
id: "mod:feature-chat"
entityType: "Module"
title: "Feature Chat"
summary: "Autonomous conversational timeline and multi-modal prompt composer widgets supporting streaming turns, tool accordions, Undo, / commands, and @ mentions."
layer: "Features"
status: "active"
updated_at: "2026-11-19"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["chat-timeline", "prompt-composer", "interactive-cards"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptAutocompletePaletteView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptNativeTextEditor.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatToolAndDirectiveCardsView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTurnRowView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# Feature Chat

Autonomous conversational timeline and multi-modal prompt composer widgets supporting streaming turns, tool accordions, Undo, / commands, and @ mentions.

## 1. Architectural Role
- Renders the unified orchestrator/user turn feed (ChatTimelineWidget) with collapsible tool/hook accordions, checkpoint Undo, and interactive /grill-me and /learn cards.
- Provides the fixed-height PromptComposerWidget backed by PromptNativeTextEditor (scrollable NSTextView with real UTF-16 caret and keyboard interception), non-activating NSPanel `/` and `@` cascading menus, chromeless icon controls, dismissible Read-Only chip, voice auto-stop, and injected LeadingControlAccessory.

## 2. Hard Invariants & Boundaries
- Consumes ChatSessionStore and PromptComposerStore over DesignSystem; encapsulates `internal import AppKit` strictly in PromptNativeTextEditor and clipboard helpers, never importing Engine*, SourceControlStore, or FeatureSourceControl.

## 3. State & Data Rules
- Delegates all prompt submissions, cancellations, undo rollbacks, and autocomplete queries through store action ports.

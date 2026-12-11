---
id: "mod:feature-chat.composer"
entityType: "Module"
title: "FeatureChat — Composer"
summary: "Always-active prompt composer with native NSTextView editing, inline attachment/mention strip, non-activating / and @ palettes, voice input, and Micro-VM permission gating."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["prompt-composer", "autocomplete-palette", "attachments"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptAutocompletePaletteView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerAttachmentStripView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerDropHelper.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerSteeringBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptNativeTextEditor.swift"
test_files:
  - "UITests/Suites/ChatAndComposerUITests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureChat — Composer

Always-active prompt composer with native NSTextView editing, inline attachment/mention strip, non-activating / and @ palettes, voice input, and Micro-VM permission gating.

## 1. Architectural Role
- Provides `PromptComposerWidget` backed by `PromptNativeTextEditor` (scrollable `NSTextView` with real UTF-16 caret, keyboard interception, `Cmd+V` image/file paste vs plain-text path paste, and AppKit drop routing) and non-activating `NSPanel` `/` and `@` cascading menus (`PromptAutocompletePaletteView`).
- Renders `PromptComposerSteeringBarView` (active session `ContextSteeringScope` chip bar with 1-click `Clear` dispatching `.clearContextSteeringScope`), `PromptComposerAttachmentStripView` (inline thumbnails, document icons, hover path tooltips, hover remove, and `@`-mentions), and `PromptComposerControlBarView` (separate `Stop` and `Queue` controls during active turns, project-gated `Race 2x` / `/race` toggle, dismissible Read-Only chip, voice auto-stop, and 3-mode `Local Permissions` selector).

## 2. Hard Invariants & Boundaries
- Encapsulates `internal import AppKit` strictly inside `PromptNativeTextEditor` and `PromptComposerDropHelper`; never imports `Engine*`, `PlatformServices`, or sibling `Feature*` targets.
- Restricts file/image drag-and-drop exclusively to `PromptComposerWidget` and keeps dropped/pasted items as drafts until submission.

## 3. State & Data Rules
- Delegates draft text, attachment caps, autocomplete queries, voice toggles, and permission updates through `PromptComposerStore`; gates `.turbo` on `isMicroVMReady` with fail-closed routing to `.settings(.general)`.

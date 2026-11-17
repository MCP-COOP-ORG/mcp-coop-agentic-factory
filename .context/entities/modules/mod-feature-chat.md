---
id: "mod:feature-chat"
entityType: "Module"
title: "Feature Chat"
summary: "Feature Chat module within build unit FeatureChat (6 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureChat"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["feature-chat"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptAutocompletePaletteView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Composer/PromptComposerWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatToolAndDirectiveCardsView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTurnRowView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Chat

Feature Chat module within build unit FeatureChat (6 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

---
id: "sys:features"
entityType: "System"
title: "Features System"
summary: "Seven isolated main-actor feature widget modules rendering projects, orchestration, chat, terminal, source control, diagnostics, and settings."
layer: "Features"
status: "active"
updated_at: "2026-11-30"
tags: ["feature-widgets", "modular-ui", "vertical-slices"]
relations:
  - type: "CONTAINS"
    target: "[[mod-feature-chat]]"
  - type: "CONTAINS"
    target: "[[mod-feature-diagnostics]]"
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration]]"
  - type: "CONTAINS"
    target: "[[mod-feature-projects]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings]]"
  - type: "CONTAINS"
    target: "[[mod-feature-source-control]]"
  - type: "CONTAINS"
    target: "[[mod-feature-terminal]]"
  - type: "USES"
    target: "[[sys-presentation]]"
---
# Features System

Seven isolated main-actor feature widget modules rendering projects, orchestration, chat, terminal, source control, diagnostics, and settings.

## 1. Architectural Role
- Delivers self-contained, position-independent UI widgets that mount into WorkbenchShell slots, drawers, or modals without layout-specific coupling.
- Isolates heavy third-party UI toolkits to single leaf targets (SwiftTerm in FeatureTerminal and STTextView in FeatureSourceControl).

## 2. Hard Invariants & Boundaries
- Zero horizontal imports between Feature* targets and zero direct imports of Engine* or PlatformServices.
- All user-facing copy, icons, colors, and UI test selectors resolve exclusively through DesignSystem.

## 3. State & Data Rules
- Widgets read observable stores via environment injection and dispatch user intents strictly through store action ports and ModalRouter.

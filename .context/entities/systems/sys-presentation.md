---
id: "sys:presentation"
entityType: "System"
title: "Presentation System"
summary: "Main-actor reactive presentation state stores and token-driven DesignSystem primitives, molecular patterns, bilingual localization, and WorkbenchShell."
layer: "Presentation"
status: "active"
updated_at: "2026-11-17"
tags: ["reactive-stores", "design-tokens", "workbench-shell"]
relations:
  - type: "CONTAINS"
    target: "[[mod-design-system]]"
  - type: "CONTAINS"
    target: "[[mod-presentation-state]]"
  - type: "CONTAINS"
    target: "[[dec-2026-11-17-ui-state-design-system]]"
  - type: "USES"
    target: "[[sys-foundation]]"
---
# Presentation System

Main-actor reactive presentation state stores and token-driven DesignSystem primitives, molecular patterns, bilingual localization, and WorkbenchShell.

## 1. Architectural Role
- Bridges pure Domain snapshots and struct-witness action ports into observable main-actor stores consumed by autonomous feature widgets.
- Centralizes semantic ThemePalette tokens, AppSymbols, bilingual EN/RU string catalogs, accessibility selectors, .plain controls, and four-slot window geometry.

## 2. Hard Invariants & Boundaries
- PresentationState and DesignSystem depend solely on Domain and never import Engine*, PlatformServices, or individual Feature* targets.
- Prohibits raw hex colors, magic spacing numbers, hardcoded SF Symbol literals, bordered system controls, and Bundle.main lookups.

## 3. State & Data Rules
- Reactive stores hold projection-ready UI state and support instant in-memory .previewMock bootstrapping without booting runtime actors.

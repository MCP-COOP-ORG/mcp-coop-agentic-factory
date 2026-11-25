---
id: "sys:presentation"
entityType: "System"
title: "Presentation System"
summary: "Main-actor reactive presentation state stores and token-driven DesignSystem primitives, molecular patterns, bilingual localization, and WorkbenchShell."
layer: "Presentation"
status: "active"
updated_at: "2026-11-25"
tags: ["reactive-stores", "udf-ssot", "design-tokens", "workbench-shell"]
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

Main-actor reactive presentation state stores, UDF workspace SSOT, and token-driven DesignSystem primitives, molecular patterns, bilingual localization, and WorkbenchShell.

## 1. Architectural Role
- Centralizes `AppWorkspaceContext` SSOT, `WorkbenchEventDispatcher` UDF event/action routing, and `8` domain `@Observable` stores + `ModalRouter` over struct-witness `*ActionPort` contracts.
- Provides `24`-slot semantic `ThemePalette` tokens, `AppSymbols`, bilingual EN/RU string catalogs, accessibility selectors, `.plain` controls, and four-slot `WorkbenchShell` geometry.

## 2. Hard Invariants & Boundaries
- `PresentationState` and `DesignSystem` depend solely on `sys-foundation` (`Domain` and `CommonFoundation`) and never import `Engine*`, `PlatformServices`, or individual `Feature*` targets.
- Prohibits raw hex colors, magic spacing numbers, hardcoded SF Symbol literals, bordered system controls, and `Bundle.main` lookups.

## 3. State & Data Rules
- Reactive stores hold projection-ready UI state with hydration buffering, reference-counted loading indicators, and instant in-memory `.previewMock` bootstrapping without booting runtime actors.

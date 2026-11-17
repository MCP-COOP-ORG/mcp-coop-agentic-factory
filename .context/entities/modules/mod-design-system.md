---
id: "mod:design-system"
entityType: "Module"
title: "Design System Hub"
summary: "Unified main-actor UI construction kit grouping tokens, bilingual localization, accessibility IDs, .plain primitives, patterns, shell layout, and gallery."
layer: "Presentation"
status: "active"
updated_at: "2026-11-17"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["design-system-hub", "theming-architecture", "ui-kit"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-design-system-accessibility]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-app-kit-bridges]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-gallery]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-localization]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-patterns]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-primitives]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-shell]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-tokens]]"
---
# Design System Hub

Unified main-actor UI construction kit grouping tokens, bilingual localization, accessibility IDs, .plain primitives, patterns, shell layout, and gallery.

## 1. Architectural Role
- Consolidates all eight visual, localization, accessibility, and window-layout submodules into a single reusable target shared by every Feature* slice.
- Enables rapid full-app visual or layout redesigns without modifying domain contracts or feature business bindings.

## 2. Hard Invariants & Boundaries
- Depends solely on Domain; zero imports of PresentationState, Engine*, PlatformServices, or Feature* modules.

## 3. State & Data Rules
- Exposes main-actor visual components, environment theme keys, and live locale resolution via Bundle.module.

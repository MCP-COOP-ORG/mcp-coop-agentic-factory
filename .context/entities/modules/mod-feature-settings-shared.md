---
id: "mod:feature-settings.shared"
entityType: "Module"
title: "FeatureSettings — Shared"
summary: "Reusable layout components for the settings modal: section headers, compact rows, and three-group sidebar navigation."
layer: "Features"
status: "active"
updated_at: "2026-12-12"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["shared"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Shared/SettingsModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Shared/SettingsSharedComponents.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Shared

Shared presentation building blocks reused across all `FeatureSettings` sections.

## 1. Architectural Role
- Provides `SettingsSectionHeader`, `SettingsCompactRow`, and `SettingsSidebarView` for consistent geometry and section switching.

## 2. Hard Invariants & Boundaries
- Pure SwiftUI over `DesignSystem` tokens and `SettingsSection`; zero `AppKit` or `Engine*` dependencies.

## 3. State & Data Rules
- Stateless view primitives driven by bindings (`selection: Binding<SettingsSection>`) and `LanguageManager`.

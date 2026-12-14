---
id: "mod:feature-settings.sections"
entityType: "Module"
title: "FeatureSettings — Sections"
summary: "Settings detail sections for General runtime/sandbox, Appearance/IDE, Shortcuts, Connectors, Eval Cases, and per-project security policies."
layer: "Features"
status: "active"
updated_at: "2026-12-12"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["sections"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/AppUpdatesSettingsCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ConnectorsSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/EvalCasesSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/GeneralAppearanceSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ProjectMCPSettingsCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ProjectSettingsSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/RuntimeSandboxSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ShortcutsSectionView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Sections

FeatureSettings — Sections hosts the main right-pane configuration views rendered by `SettingsModalWidget`.

## 1. Architectural Role
- Implements `RuntimeSandboxSectionView`, `GeneralAppearanceSectionView`, `ShortcutsSectionView`, `ConnectorsSectionView`, `EvalCasesSectionView`, and `ProjectSettingsSectionView`.

## 2. Hard Invariants & Boundaries
- Pure SwiftUI over `DesignSystem` and `PresentationState`; forbids `AppKit`, `Engine*`, and horizontal `Feature*` imports.

## 3. State & Data Rules
- Reads `@Observable` stores from environment and commits validated user mutations through store methods (`SettingsStore`, `ProjectsStore`, `OrchestrationStore`).

---
id: "mod:feature-settings"
entityType: "Module"
title: "Feature Settings"
summary: "Feature Settings module within build unit FeatureSettings (5 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["feature-settings"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelAndMCPEditorModals.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Models/ModelsCatalogSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/GeneralAppearanceSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/RuntimeSandboxSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/SettingsModalWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Settings

Feature Settings module within build unit FeatureSettings (5 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

---
id: "mod:feature-settings.editors"
entityType: "Module"
title: "FeatureSettings — Editors"
summary: "Inline form editors for MCP connectors, LLM model descriptors, model metadata, and readiness probe panels."
layer: "Features"
status: "active"
updated_at: "2026-12-12"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["editors"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/MCPConnectorFormView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelEditorFormView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelMetadataEditorSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelReadinessProbePanelView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Editors

Inline editors embedded inside `ModelsCatalogSectionView` and `ConnectorsSectionView`.

## 1. Architectural Role
- Provides `MCPConnectorFormView`, `ModelEditorFormView`, `ModelMetadataEditorSectionView`, and `ModelReadinessProbePanelView` for inline configuration without nested modals.

## 2. Hard Invariants & Boundaries
- Pure SwiftUI over `DesignSystem` and `PresentationState`; forbids direct Keychain or network access.

## 3. State & Data Rules
- Holds ephemeral form drafts in local `@State` and commits validated drafts via `SettingsStore` and `OrchestrationStore`.

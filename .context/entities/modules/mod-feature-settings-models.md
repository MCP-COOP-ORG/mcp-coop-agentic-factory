---
id: "mod:feature-settings.models"
entityType: "Module"
title: "FeatureSettings — Models"
summary: "Single-open LLM model catalog accordion view with readiness passport badges and inline creation."
layer: "Features"
status: "active"
updated_at: "2026-12-12"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["models"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Models/ModelsCatalogSectionView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Models

Model catalog management section inside `SettingsModalWidget`.

## 1. Architectural Role
- Renders `ModelsCatalogSectionView` with single-open accordion editing, readiness passport status, and inline model onboarding.

## 2. Hard Invariants & Boundaries
- Pure SwiftUI over `DesignSystem` and `PresentationState`; delegates all persistence and readiness probes to `SettingsStore`.

## 3. State & Data Rules
- Synchronizes `SettingsStore.modelCatalog` and API key presence indicators without caching raw secrets.

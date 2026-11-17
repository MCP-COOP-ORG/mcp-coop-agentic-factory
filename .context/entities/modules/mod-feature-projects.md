---
id: "mod:feature-projects"
entityType: "Module"
title: "Feature Projects"
summary: "Feature Projects module within build unit FeatureProjects (4 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureProjects"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["feature-projects"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Conversations/ConversationsListView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Projects/ProjectsFolderTreeView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/ProjectsCatalogWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Shared/SessionTreeRowView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Projects

Feature Projects module within build unit FeatureProjects (4 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

---
id: "mod:feature-projects"
entityType: "Module"
title: "Feature Projects"
summary: "Position-independent project catalog and conversation list widget supporting search, pinning, archiving, inline rename, and Scratch-to-Project promotion."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureProjects"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["project-tree", "session-catalog", "scratch-promotion"]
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

Position-independent project catalog and conversation list widget supporting search, pinning, archiving, inline rename, and Scratch-to-Project promotion.

## 1. Architectural Role
- Exports ProjectsCatalogWidget combining the two-level project folder tree and standalone Scratch/Pinned/Archived conversations list over DSTreeRow.

## 2. Hard Invariants & Boundaries
- Reads ProjectsStore via environment injection and builds UI strictly from DesignSystem with zero filesystem I/O or horizontal feature imports.

## 3. State & Data Rules
- Maintains local search/expansion UI state and dispatches session lifecycle mutations through ProjectsStore.

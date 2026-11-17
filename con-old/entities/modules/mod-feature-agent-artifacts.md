---
id: "module:feature.agent-artifacts"
entityType: "Module"
title: "Inspector Artifacts Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-07"
superseded_by: null
tags: ["inspector-artifacts", "artifact-categories", "quarantine-preview", "sort-filter"]
source_files:
  - "agentic-factory/Features/AgentArtifacts/Models/AgentArtifactsSortCriteria.swift"
  - "agentic-factory/Features/AgentArtifacts/ViewModels/AgentArtifactsViewModel.swift"
  - "agentic-factory/Features/AgentArtifacts/Views/AgentArtifactsView.swift"
  - "agentic-factory/Features/AgentArtifacts/Components/AgentArtifactRowView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Inspector Artifacts Feature (`module:feature.agent-artifacts`)

> Powers the Inspector `Artifacts` tab, displaying quarantined session plans, walkthroughs, images, and attached context files inside collapsible category groups.

## 1. Architectural Responsibility
- Implements the isolated `Features` module for the third Inspector tab (`Artifacts`) without importing sibling Inspector or Workspace features.
- Synchronizes live session artifacts from `SessionArtifactStore` into collapsible category groups (`Plans`, `Walkthroughs`, `Images`, `Attached Files`) with capsule sort/filter controls.
- Enforces an honest empty runtime baseline (`0` mock items in production), reserving `AgentArtifactSampleCatalog` strictly for `#Preview` and unit tests.

## 2. Key Subsystems & Types
- **`AgentArtifactsViewModel`** — `@MainActor @Observable` view model managing live artifact items, category filter state via `InspectorTabFeatureViewModel`, and group expansion via `InspectorGroupExpansionState`.
- **`AgentArtifactsSortCriteria`** — Conforms `AgentArtifactKind` to `InspectorSortCriterion`, mapping each category to semantic SF Symbols (`map`, `text.badge.checkmark`, `photo.on.rectangle`, `paperclip`).
- **`AgentArtifactsView`** — Composes `InspectorTabScaffoldView` and collapsible category headers (`InspectorCollapsibleGroupView`) over the filtered artifact groups.
- **`AgentArtifactRowView`** — Renders indented file rows with `.ext` warning-color suffix highlighting, overflow-only tooltips, and Finder/QuickLook context menus.

## 3. Graph Relations
- **Implements / Exposes:** [[con-inspector-artifacts-context]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

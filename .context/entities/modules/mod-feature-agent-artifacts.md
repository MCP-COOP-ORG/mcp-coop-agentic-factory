---
id: "module:feature.agent-artifacts"
entityType: "Module"
title: "AgentArtifacts Inspector Category Stream Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swiftui", "inspector", "artifacts", "agent-artifacts", "quarantine", "context"]
source_files:
  - "agentic-factory/Domain/Models/AgentArtifactModels.swift"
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
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.AgentArtifacts` (`module:feature.agent-artifacts`)

## Summary
Isolated feature powering the third Inspector tab (`Artifacts`). Displays agent-generated artifacts grouped into collapsible borderless category sections (`InspectorCollapsibleGroupView`, expanded by default) whose headers use the industry-standard sort criterion icons (`map`, `text.badge.checkmark`, `photo.on.rectangle`, `paperclip`) and localized category titles (`Plans`, `Walkthroughs`, `Images`, `Attached Files`), containing indented icon-less file rows (`AgentArtifactRowView`) with `.ext` warning-color suffix highlighting and conditional truncation tooltips (`InspectorFileNameTextView`).

## Architecture & Responsibilities
- **`AgentArtifactModels` (`Domain/Models/AgentArtifactModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`) domain models:
    - `AgentArtifactKind` (`.plan`, `.walkthrough`, `.image`, `.attachment`)
    - `AgentArtifactItem` (conforms to `InspectorCriterionAssociable` and `InspectorFileNamedItem`)
    - `AgentArtifactCategoryGroup` (groups artifact files under their `AgentArtifactKind`)
- **`AgentArtifactsSortCriteria` (`Features/AgentArtifacts/Models/AgentArtifactsSortCriteria.swift`)**:
  - Adapts `AgentArtifactKind` to `InspectorSortCriterion` (`All`, `Plans`, `Walkthroughs`, `Images`, `Attached Files`) using `AppSymbols` (`map`, `text.badge.checkmark`, `photo.on.rectangle`, `paperclip`).
- **`AgentArtifactsViewModel` (`Features/AgentArtifacts/ViewModels/AgentArtifactsViewModel.swift`)**:
  - `@Observable @MainActor` ViewModel delegating sort and scroll-fade state to `InspectorTabFeatureViewModel<AgentArtifactKind>` via `InspectorTabViewModelDelegating`, and category expansion state to `InspectorGroupExpansionState<AgentArtifactKind>`.
  - Groups `filteredItems` into `filteredGroups: [AgentArtifactCategoryGroup]`, keeps all 4 categories expanded by default, and seeds 8 realistic sample artifact files across all 4 categories.
- **`AgentArtifactsView` & `AgentArtifactRowView` (`Features/AgentArtifacts/Views/` & `Components/`)**:
  - Reuses `InspectorTabScaffoldView` and `InspectorCollapsibleGroupView` for category headers and renders indented icon-less file rows via `AgentArtifactRowView` (`InspectorFileNameTextView` + `.inspectorInteractiveFileRowChrome`).

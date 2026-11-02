---
id: "module:feature.inspector"
entityType: "Module"
title: "Features.Inspector — Auxiliary 30% Inspection Column (Logs / Changes / Artifacts)"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swift", "swiftui", "inspector", "logs", "changes", "artifacts", "domain", "sort"]
source_files:
  - "agentic-factory/Features/Inspector/Models/InspectorTab.swift"
  - "agentic-factory/Features/Inspector/ViewModels/InspectorViewModel.swift"
  - "agentic-factory/Features/Inspector/Views/InspectorView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-logs"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-artifacts"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Inspector Feature (`Features/Inspector` & `Domain/Models`)

## Summary
The auxiliary column of the main window (`30%` of the workspace split width, minimum `200pt`). Provides real-time inspection of agent activity across three isolated feature tabs (`Logs`, `Changes`, `Artifacts`), each equipped with a centered top capsule sort/filter bar (`AppSegmentedTabPicker` + `AppSortState`) where all icon tabs share uniform dimensions and the first item is always `All / Reset Sort`.

## Architecture & Responsibilities
- **`InspectorDomainModels` & `InspectorSampleCatalogs` (`Domain/Models/InspectorDomainModels.swift`, `Domain/Models/InspectorSampleCatalogs.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`) protocols `InspectorCriterionAssociable`, `InspectorFileNamedItem` (`fileExtensionWithDot`, `fullTooltipText`), `InspectorFileSyntaxTokens` (`normalizeFileName`, `normalizeDirectoryPath`), and static sample fixture catalogs (`AgentLogSampleCatalog`, `AgentChangeSampleCatalog`, `AgentArtifactSampleCatalog`).
- **`InspectorTab` (`Models/InspectorTab.swift`)**:
  - Conforms to `AppSegmentedTabItem` with cases `.logs`, `.changes`, and `.artifacts`.
- **`InspectorViewModel` (`ViewModels/InspectorViewModel.swift`)**:
  - `@Observable @MainActor` coordinator managing top tab state via `SegmentedTabState<InspectorTab>` and holding isolated per-tab feature ViewModels (`AgentLogsViewModel`, `AgentChangesViewModel`, `AgentArtifactsViewModel`) so each tab preserves its sort and group expansion state across tab switches.
- **`AppInspectorScaffoldPrimitives` (`Core/Components/AppInspectorScaffoldPrimitives.swift`)**:
  - Shared contracts (`InspectorSortCriterion`, `InspectorTabViewModelDelegating`, `InspectorStreamTabViewModelDelegating`, `InspectorCollapsibleGroupTabViewModelDelegating`), state machines (`InspectorTabFeatureViewModel<Criterion>`, `InspectorGroupExpansionState<Key>`), and reusable borderless UI primitives (`InspectorTabScaffoldView`, `InspectorItemStreamListView`, `InspectorCollapsibleGroupView`, `InspectorFileNameTextView` + `.inspectorInteractiveFileRowChrome`) promoted into `Core/Components` (`100% DRY` across `AgentLogs`, `AgentChanges`, and `AgentArtifacts`).
- **`InspectorView` (`Views/InspectorView.swift`)**:
  - Renders the centered `AppSegmentedTabPicker` header and routes the `AppSurfaceCardView` container to the active tab's isolated feature view (`AgentLogsView`, `AgentChangesView`, or `AgentArtifactsView`).

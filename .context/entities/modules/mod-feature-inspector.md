---
id: mod-feature-inspector
type: module
status: active
created: 2026-10-29
updated: 2026-10-31
author: agent
tags: [swiftui, inspector, logs, changes, artifacts, domain, sort]
depends_on: [mod-core-theme, mod-core-localization, mod-core-accessibility, mod-core-components, mod-feature-agent-logs, mod-feature-agent-changes]
---

# Inspector Feature (`Features/Inspector` & `Domain/Models`)

## Summary
The auxiliary column of the main window (`30%` of the workspace split width, minimum `200pt`). Provides real-time inspection of agent activity across three isolated feature tabs (`Logs`, `Changes`, `Artifacts`), each equipped with a centered top capsule sort/filter bar (`AppSegmentedTabPicker` + `AppSortState`) where all icon tabs share uniform dimensions and the first item is always `All / Reset Sort`.

## Architecture & Responsibilities
- **`InspectorDomainModels` (`Domain/Models/InspectorDomainModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`) protocol `InspectorCriterionAssociable` and `AgentArtifactKind` (`.plan`, `.walkthrough`, `.image`, `.attachment`).
- **`InspectorTab` (`Models/InspectorTab.swift`)**:
  - Conforms to `AppSegmentedTabItem` with cases `.logs`, `.changes`, and `.artifacts`.
- **`InspectorSortCriteria` (`Models/InspectorSortCriteria.swift`)**:
  - Defines `InspectorSortCriterion` and maps `AgentArtifactKind` to `InspectorSortCriterion`.
- **`InspectorViewModel` & `InspectorTabFeatureViewModel<Criterion>` (`ViewModels/InspectorViewModel.swift`)**:
  - `@Observable @MainActor` coordinator managing top tab state via `SegmentedTabState<InspectorTab>` and holding isolated per-tab feature ViewModels (`AgentLogsViewModel`, `AgentChangesViewModel`, `ArtifactsInspectorViewModel`) so each tab preserves its sort state across tab switches.
- **`InspectorTabScaffoldView` & `InspectorItemStreamListView` (`Components/InspectorTabScaffoldView.swift`)**:
  - Reusable borderless scaffold rendering the centered top capsule sort bar (`AppSegmentedTabPicker`) and scrollable animated stream list (`InspectorItemStreamListView`) with top/bottom scroll-edge fade masks (`100% DRY` across `AgentLogsView` and `AgentChangesView`).
- **`InspectorView` & `ArtifactsInspectorView` (`Views/`)**:
  - Renders the centered `AppSegmentedTabPicker` header and routes the `AppSurfaceCardView` container to the active tab's isolated feature view (`AgentLogsView`, `AgentChangesView`, or `ArtifactsInspectorView`).

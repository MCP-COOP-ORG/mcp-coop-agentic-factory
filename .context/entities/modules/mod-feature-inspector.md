---
id: mod-feature-inspector
type: module
status: active
created: 2026-10-29
updated: 2026-10-31
author: agent
tags: [swiftui, inspector, logs, changes, artifacts, domain, sort]
depends_on: [mod-core-theme, mod-core-localization, mod-core-accessibility, mod-core-components]
---

# Inspector Feature (`Features/Inspector` & `Domain/Models`)

## Summary
The auxiliary column of the main window (`30%` of the workspace split width, minimum `200pt`). Provides real-time inspection of agent activity across three isolated feature tabs (`Logs`, `Changes`, `Artifacts`), each equipped with a centered top capsule sort/filter bar (`AppSegmentedTabPicker` + `AppSortState`) where all icon tabs share uniform dimensions and the first item is always `All / Reset Sort`.

## Architecture & Responsibilities
- **`InspectorDomainModels` (`Domain/Models/InspectorDomainModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`, `Codable`, `CaseIterable`, `Identifiable`) domain category models:
    - `AgentLogLevel` (`.success`, `.info`, `.warning`, `.error`)
    - `WorkspaceChangeKind` (`.added`, `.modified`)
    - `AgentArtifactKind` (`.plan`, `.walkthrough`, `.image`, `.attachment`)
- **`InspectorTab` (`Models/InspectorTab.swift`)**:
  - Conforms to `AppSegmentedTabItem` with cases `.logs`, `.changes`, and `.artifacts`.
- **`InspectorSortCriteria` (`Models/InspectorSortCriteria.swift`)**:
  - Maps `AgentLogLevel`, `WorkspaceChangeKind`, and `AgentArtifactKind` to `AppSortCriterion` (`title`, `systemImage`, `accessibilityID`).
- **`InspectorViewModel` & `InspectorTabFeatureViewModel<Criterion>` (`ViewModels/InspectorViewModel.swift`)**:
  - `@Observable @MainActor` coordinator managing top tab state via `SegmentedTabState<InspectorTab>` and holding isolated per-tab feature ViewModels (`LogsInspectorViewModel`, `ChangesInspectorViewModel`, `ArtifactsInspectorViewModel`) so each tab preserves its sort state across tab switches.
- **`InspectorTabScaffoldView` (`Components/InspectorTabScaffoldView.swift`)**:
  - Reusable borderless scaffold rendering the centered top capsule sort bar (`AppSegmentedTabPicker`) and bottom feature content area without a horizontal divider.
- **`InspectorView`, `LogsInspectorView`, `ChangesInspectorView`, `ArtifactsInspectorView` (`Views/`)**:
  - Renders the centered `AppSegmentedTabPicker` header and routes the `AppSurfaceCardView` container to the active tab's isolated feature view (`LogsInspectorView`, `ChangesInspectorView`, or `ArtifactsInspectorView`).

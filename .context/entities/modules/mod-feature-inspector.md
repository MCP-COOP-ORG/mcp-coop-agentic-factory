---
id: mod-feature-inspector
type: module
status: active
created: 2026-10-29
updated: 2026-10-31
author: agent
tags: [swiftui, inspector, logs, changes, artifacts, domain, sort]
depends_on: [mod-core-theme, mod-core-localization, mod-core-accessibility, mod-core-components, mod-feature-agent-logs, mod-feature-agent-changes, mod-feature-agent-artifacts]
---

# Inspector Feature (`Features/Inspector` & `Domain/Models`)

## Summary
The auxiliary column of the main window (`30%` of the workspace split width, minimum `200pt`). Provides real-time inspection of agent activity across three isolated feature tabs (`Logs`, `Changes`, `Artifacts`), each equipped with a centered top capsule sort/filter bar (`AppSegmentedTabPicker` + `AppSortState`) where all icon tabs share uniform dimensions and the first item is always `All / Reset Sort`.

## Architecture & Responsibilities
- **`InspectorDomainModels` (`Domain/Models/InspectorDomainModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`) protocols `InspectorCriterionAssociable`, `InspectorFileNamedItem` (`fileExtensionWithDot`, `fullTooltipText`), and `InspectorFileSyntaxTokens` (`normalizeFileName`, `normalizeDirectoryPath`).
- **`InspectorTab` (`Models/InspectorTab.swift`)**:
  - Conforms to `AppSegmentedTabItem` with cases `.logs`, `.changes`, and `.artifacts`.
- **`InspectorSortCriteria` (`Models/InspectorSortCriteria.swift`)**:
  - Defines `InspectorSortCriterion` contract for per-tab capsule sort criteria.
- **`InspectorViewModel`, `InspectorTabFeatureViewModel<Criterion>`, & `InspectorGroupExpansionState<Key>` (`ViewModels/InspectorViewModel.swift`)**:
  - `@Observable @MainActor` coordinator managing top tab state via `SegmentedTabState<InspectorTab>` and holding isolated per-tab feature ViewModels (`AgentLogsViewModel`, `AgentChangesViewModel`, `AgentArtifactsViewModel`) so each tab preserves its sort and group expansion state across tab switches.
- **`InspectorTabScaffoldView`, `InspectorItemStreamListView`, `InspectorCollapsibleGroupView`, & `InspectorFileNameTextView` (`Components/InspectorTabScaffoldView.swift`)**:
  - Reusable borderless scaffold rendering the centered top capsule sort bar (`AppSegmentedTabPicker`), scrollable animated stream list (`InspectorItemStreamListView`) with top/bottom scroll-edge fade masks, collapsible borderless group header (`InspectorCollapsibleGroupView`), and `.ext`-highlighted file row primitives (`InspectorFileNameTextView` + `.inspectorInteractiveFileRowChrome`) (`100% DRY` across `AgentLogs`, `AgentChanges`, and `AgentArtifacts`).
- **`InspectorView` (`Views/InspectorView.swift`)**:
  - Renders the centered `AppSegmentedTabPicker` header and routes the `AppSurfaceCardView` container to the active tab's isolated feature view (`AgentLogsView`, `AgentChangesView`, or `AgentArtifactsView`).

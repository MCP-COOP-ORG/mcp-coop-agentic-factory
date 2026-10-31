---
id: "module:feature.workspace"
entityType: "Module"
title: "Features.Workspace — Central Workspace Column (70%), Top Tab Switcher (Pipeline/Harness/Context), and 30%/70% Vertical Split"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swift", "swiftui", "workspace", "split-view", "tabs", "view-model", "observable"]
source_files:
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
  - "agentic-factoryTests/Features/Workspace/ViewModels/WorkspaceViewModelTests.swift"
  - "agentic-factoryUITests/Features/Workspace/WorkspaceUITests.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:feature.inspector"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-output"
  - type: "DEPENDS_ON"
    target: "module:feature.prompt-composer"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.Workspace` (`module:feature.workspace`)

## Responsibility
Provides the central workspace column (`WorkspaceView`, 70% horizontal width) and the root horizontal split coordinator (`WorkspaceSplitView`, 70% `WorkspaceView` / 30% `InspectorView` with a minimum `200pt` width on `InspectorView`). Inside `WorkspaceView`, it renders a unified header bar (persistent `Workspace` title on the left + centered `AppSegmentedTabPicker` for `Pipeline`, `Harness`, `Context`), a top 30% content section (`minHeight: 220pt`) whose view is driven by the selected tab, a `1pt` horizontal `AppDivider`, and a bottom 70% section (`minHeight: 300pt`) hosting the borderless `AgentOutputView` (`module:feature.agent-output`, with `30pt` vertical spacing top & bottom) and the bottom-pinned `PromptComposerView` (`module:feature.prompt-composer`).

## Public Surface & Key Types
* **`enum WorkspaceTopTab`** ([`WorkspaceTopTab.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift))
  * Conforms to `AppSegmentedTabItem`, `CaseIterable`, `Sendable`.
  * Cases: `.pipeline` (`"Pipeline"`, `AppSymbols.tabPipeline`), `.harness` (`"Harness"`, `AppSymbols.tabHarness`), `.context` (`"Context"`, `AppSymbols.tabContext`).
* **`@Observable @MainActor final class WorkspaceViewModel`** ([`WorkspaceViewModel.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift))
  * Exposes persistent localized `title` (`AppStrings.workspaceTitle`: `"Workspace"` / `"Рабочая область"`).
  * Manages `availableTabs: [WorkspaceTopTab]`, `selectedTab: WorkspaceTopTab`, `selectTab(_:)`, `configureTabs(_:)`, and `onTabSelected` callback via generic `SegmentedTabState<WorkspaceTopTab>`.
  * Computes horizontal split widths via `columnWidths(forTotalWidth:dimensions:)` (`70%` / `30%`, `minWidth: 200pt` for `Inspector`) and vertical split heights via `sectionHeights(forAvailableHeight:dimensions:)` (`30%` top `minHeight: 220pt` / `70%` bottom `minHeight: 300pt`).
* **`struct WorkspaceSplitView: View` & `struct WorkspaceView: View`** ([`WorkspaceView.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Views/WorkspaceView.swift))
  * Mirrors column order (`WorkspaceView` <-> `InspectorView`) when `isMirrored` switches between `false` and `true`, coordinates `AgentOutputViewModel` with `PromptComposerViewModel.onSubmitPrompt`, and hosts `AgentOutputView` above `PromptComposerView` in the 70% lower workspace area.

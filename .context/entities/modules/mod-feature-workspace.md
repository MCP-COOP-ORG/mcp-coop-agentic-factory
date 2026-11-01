---
id: "module:feature.workspace"
entityType: "Module"
title: "Features.Workspace — Central Workspace Column (70%), Top Tab Switcher (Pipeline/Harness/Context), Unified Top Columns Scaffold, and 30%/70% Vertical Split"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-01"
superseded_by: null
tags: ["macos", "swift", "swiftui", "workspace", "split-view", "tabs", "columns", "view-model", "observable"]
source_files:
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopColumn.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopColumnScaffoldView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopAreaView.swift"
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
    target: "module:core.components"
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
Provides the central workspace column (`WorkspaceView`, 70% horizontal width) and the root horizontal split coordinator (`WorkspaceSplitView`, 70% `WorkspaceView` / 30% `InspectorView` with a minimum `200pt` width on `InspectorView`). Inside `WorkspaceView`, it renders:
1. Unified header bar (persistent `Workspace` title on the left + centered `AppSegmentedTabPicker` for `Pipeline`, `Harness`, `Context` with SF Symbol icons).
2. Top 30% content section (`WorkspaceTopAreaView`, `minHeight: 220pt`) split horizontally into:
   - Left borderless `Agents` panel (`250pt`, `WorkspaceTopColumnScaffoldView` with `.borderless`) featuring a centered `.compactSection` header (`Agents`) and vertically scrollable agent selector (`[MA]`, `[SA-1]`, `[SA-2]`) with `appScrollEdgeFade`.
   - Vertical `1pt` `AppDivider`.
   - Right multi-column area (`0...5` columns) using `WorkspaceTopColumnScaffoldView` with `.surfaceCard`:
     - `Pipeline`: 3 columns (`Hooks`, `MCP`, `Models`) with centered non-translatable technical headers and vertical `ScrollView` + `appScrollEdgeFade` (prepared for runtime state display).
     - `Harness`: 3 columns (`Rules / Skills`, `MCP`, `Hooks`) with centered non-translatable technical headers and vertical `ScrollView` + `appScrollEdgeFade` (prepared for harness command inspection and injection).
     - `Context`: 1 card column (`Context`) with a centered non-translatable technical header and vertical `ScrollView` + `appScrollEdgeFade`.
3. Horizontal `1pt` `AppDivider(badgeText: "[MA]" / "[SA-N]")` showing the active agent badge.
4. Bottom 70% section (`minHeight: 300pt`) hosting per-agent isolated `AgentOutputView` (`module:feature.agent-output`) and bottom-pinned `PromptComposerView` (`module:feature.prompt-composer`).

## Public Surface & Key Types
* **`enum WorkspaceTopTab`** ([`WorkspaceTopTab.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift))
  * Conforms to `AppSegmentedTabItem` (`systemImage: String?` witnessing protocol requirement), `CaseIterable`, `Sendable`.
  * Cases: `.pipeline` (`defaultColumnKinds: [.hooks, .mcp, .models]`), `.harness` (`defaultColumnKinds: [.rulesAndSkills, .mcp, .hooks]`), `.context` (`defaultColumnKinds: [.context]`).
* **`enum WorkspaceTopColumnKind` & `struct WorkspaceTopColumnDescriptor`** ([`WorkspaceTopColumn.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Models/WorkspaceTopColumn.swift))
  * Pure value types describing each column in the right top area (`headerTitle`, `headerSystemImage`, `columnAccessibilityID`, `headerAccessibilityID`, `scrollViewAccessibilityID`).
* **`struct WorkspaceTopColumnScaffoldView<Content: View>`** ([`WorkspaceTopColumnScaffoldView.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Components/WorkspaceTopColumnScaffoldView.swift))
  * Reusable column scaffold supporting `.borderless` (`Agents`) and `.surfaceCard` (`Pipeline / Harness / Context`), centered `.compactSection` `AppColumnHeaderView`, and vertical `ScrollView` with `ScrollEdgeFadeState.calculate(from:)` + `appScrollEdgeFade`.
* **`@Observable @MainActor final class WorkspaceViewModel`** ([`WorkspaceViewModel.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift))
  * Manages per-agent session graph (`AgentSessionContext`: remembered `selectedTab`, `AgentOutputViewModel`, and `PromptComposerViewModel` per `AgentLogActor`), `activeTopColumns: [WorkspaceTopColumnDescriptor]`, and dynamic `0...5` column count overrides.

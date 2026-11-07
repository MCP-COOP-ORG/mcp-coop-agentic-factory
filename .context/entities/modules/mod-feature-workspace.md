---
id: "module:feature.workspace"
entityType: "Module"
title: "Features.Workspace — Central Workspace Column (70%), Top Tab Switcher (Pipeline/Harness/Context), Unified Borderless Top Columns with Flat Info Tiles, and Snug-Top / Flexible-Bottom Vertical Split"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift", "swiftui", "workspace", "split-view", "tabs", "columns", "info-tiles", "models", "popover", "worktree", "branch", "terminal", "view-model", "observable"]
source_files:
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopColumn.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceAgentSession.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceContextTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSampleTileCatalog.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceBottomControlBarView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceCheckoutSelectorView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceModelModulePopoverView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopColumnScaffoldView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopAreaView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceSectionDividerView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
  - "agentic-factoryTests/Features/Workspace/ViewModels/WorkspaceViewModelTests.swift"
  - "agentic-factoryUITests/Features/Workspace/WorkspaceUITests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:workspace.integrated-terminal"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:runtime.harness-discovery"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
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
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:feature.inspector"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-output"
  - type: "DEPENDS_ON"
    target: "module:feature.prompt-composer"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace-terminal"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: `Features.Workspace` (`module:feature.workspace`)

## Responsibility
Provides the central workspace column (`WorkspaceView`, 70% horizontal width) and the root horizontal split coordinator (`WorkspaceSplitView`, 70% `WorkspaceView` / 30% `InspectorView` with a minimum `200pt` width on `InspectorView`). Inside `WorkspaceView`, it renders:
1. Unified header bar (persistent `Workspace` title on the left + centered `AppSegmentedTabPicker` for `Pipeline`, `Harness`, `Context` with SF Symbol icons).
2. Top content section (`WorkspaceTopAreaView`, height = `topMinHeight` computed from tile tokens: snugly fits 3 tiles without scroll) split horizontally (without a vertical divider line) into:
   - Left borderless `Agents` panel (`250pt`, `WorkspaceTopColumnScaffoldView`) featuring a centered `.compactSection` header (`Agents`) and vertically scrollable `AppInfoTileListView` with the default `[MA] Orchestrator` agent locked at top (`.pinnedLocked`, idle activity ring `isSpinning: false`, dynamic tags and `i` tooltip from `AgentManifestDescriptor` in `~/.mcp-coop/config/agents.json`). Only agent tiles can have `isActive == true`.
   - Right multi-column area (`0...5` borderless columns) using the exact same `WorkspaceTopColumnScaffoldView` geometry and `AppInfoTileListView`:
     - `Pipeline`: 3 columns (`Hooks` with 5 tiles, `MCP` with 3 tiles, `Models` with `[THK]`, `[DEC]`, `[EXC]` cognitive module tiles).
     - `Harness`: 3 columns (`Rules / Skills` with 3 tiles, `MCP` with 2 tiles, `Hooks` with 5 tiles).
     - `Context`: 1 column (`Context` with 2 tiles).
3. Horizontal `1pt` `WorkspaceSectionDividerView` showing the active agent badge (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`).
4. Bottom 70% section (`minHeight: 300pt`) hosting per-agent isolated `AgentOutputView` (`module:feature.agent-output`), the `WorkspaceBottomControlBarView` (`WorkspaceCheckoutSelectorView` on `.leading` + icon-only `AppSegmentedTabPicker` `[Prompt | Terminal]` on `.trailing` with `⌘J` shortcut), and the bottom slot switching between auto-growing `PromptComposerView` (`100pt ↔ 220pt`, `module:feature.prompt-composer`) and fixed `220pt` `WorkspaceTerminalView` (`module:feature.workspace-terminal`).

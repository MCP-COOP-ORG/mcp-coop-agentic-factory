---
id: "module:feature.workspace"
entityType: "Module"
title: "Workspace Column Coordinator"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["workspace-column", "pipeline-harness-context", "info-tile-grid", "cognitive-modules", "checkout-selector", "context-tree"]
source_files:
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopColumn.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceAgentSession.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceContextTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSubagentContextTileBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTelemetryTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSampleTileCatalog.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceBottomControlBarView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceCheckoutSelectorView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceModelModulePopoverView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceSubagentControlCardView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopColumnScaffoldView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTopAreaView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceSectionDividerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceMCPServerPopoverView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceMCPEscalationBannerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceLearnProposalBannerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceTrustBannerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceShadowRunReviewBannerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceBrowserHandoffBannerView.swift"
  - "agentic-factory/Features/Workspace/BrowserViewer/AgentBrowserViewModel.swift"
  - "agentic-factory/Features/Workspace/BrowserViewer/AgentBrowserModalView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+AtMentions.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+MCPConnectors.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+SlashCommands.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+Subagents.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+BrowserSandbox.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.hardened-browser"
  - type: "IMPLEMENTS"
    target: "contract:runtime.microvm-shadow"
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:runtime.agent-caching"
  - type: "IMPLEMENTS"
    target: "contract:runtime.token-telemetry"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:runtime.llm-models"
  - type: "IMPLEMENTS"
    target: "contract:runtime.agent-manifest"
  - type: "IMPLEMENTS"
    target: "contract:runtime.harness-discovery"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:workspace.integrated-terminal"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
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
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Workspace Column Coordinator (`module:feature.workspace`)

> Coordinates the 70%-width central Workspace column, managing the `Pipeline`, `Harness`, and 3-level `Context` tile grids alongside the agent timeline and bottom input bar.

## 1. Architectural Responsibility
- Serves as the central `Features` coordinator hosting the `70% / 30%` `WorkspaceSplitView` (`WorkspaceView` + `InspectorView`) and per-agent session switching (`[MA]`, `[SA-1..3]`).
- Drives the top multi-column `AppInfoTileListView` deck across `Pipeline` (`Hooks`, `MCP`, `Models`), `Harness` (`Rules / Skills`, `MCP`, `Hooks`), and `Context` (`Context (N)`).
- Coordinates bottom checkout mode switching (`Local Checkout` vs `Worktree`) and toggles the bottom slot between `PromptComposerView` and `WorkspaceTerminalView` (`⌘J`).

## 2. Key Subsystems & Types
- **`WorkspaceViewModel` & `WorkspaceAgentSession`** — `@MainActor @Observable` coordinator managing per-agent tile states, `[THK]/[DEC]/[EXC]` model routing, harness binding, and runtime synchronization.
- **`WorkspaceView` & `WorkspaceSplitView`** — Root `70% / 30%` horizontal split container and vertical workspace layout separating the top tile deck from the bottom timeline.
- **`WorkspaceTopAreaView` & `WorkspaceTopColumnScaffoldView`** — Composes the persistent `250pt` `Agents` column alongside the dynamic `Pipeline`, `Harness`, and `Context` columns.
- **`WorkspaceContextTileTreeBuilder`** — Transforms `ContextGraphSnapshot` into a deduplicated 3-level hierarchy (`[INDEX]` at level `0`, `[MOD]`/`[DEC]` at level `1`, `[CON]` at level `2`).
- **`WorkspaceModelModulePopoverView`** — Interactive popover for assigning primary and fallback LLM models to `[THK]`, `[DEC]`, and `[EXC]` cognitive modules.
- **`WorkspaceBottomControlBarView` & `WorkspaceCheckoutSelectorView`** — Renders the `Local Checkout` / `Worktree` selector pill on the leading edge and `[Prompt | Terminal]` picker on the trailing edge.
- **`WorkspaceSubagentControlCardView`, `WorkspaceSubagentContextTileBuilder` & `WorkspaceViewModel+Subagents`** — Subagent control card banner, role-scoped Level 0 `[BRIEF]` + Level 1 `[CON]`/`[MOD]` context projection, and subagent state machine dispatch conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-llm-models]], [[con-runtime-agent-manifest]], [[con-runtime-harness-discovery]], [[con-runtime-context-graph]], [[con-session-workspace-inspector-persistence]], [[con-inspector-changes-worktree]], [[con-inspector-artifacts-context]], [[con-workspace-integrated-terminal]], [[con-runtime-token-telemetry]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-core-runtime]], [[mod-feature-inspector]], [[mod-feature-agent-output]], [[mod-feature-prompt-composer]], [[mod-feature-workspace-terminal]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

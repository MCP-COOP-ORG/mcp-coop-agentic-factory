---
id: "module:feature.agent-output"
entityType: "Module"
title: "Features.AgentOutput — Interactive Event-Sourced Agent Conversation Timeline, Adaptive User Bubbles, Undo Checkpoint Modal, Tool Accordions & Prompt Anchor Rail"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-05"
superseded_by: null
tags: ["macos", "swift", "swiftui", "agent-output", "timeline", "accordions", "undo", "checkpoints", "anchor-rail", "scroll-fade", "stream", "view-model", "observable", "clean-architecture"]
source_files:
  - "agentic-factory/Domain/Models/ConversationMessageModels.swift"
  - "agentic-factory/Domain/Models/ConversationContentParser.swift"
  - "agentic-factory/Core/Components/AgentProcessVisualMap.swift"
  - "agentic-factory/Core/Components/AppAttachmentChipView.swift"
  - "agentic-factory/Core/Components/AppRelativeTimeFormatter.swift"
  - "agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift"
  - "agentic-factory/Features/AgentOutput/ViewModels/AgentOutputViewModel.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputUserTurnBubbleView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputConfirmUndoModalView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputProcessAccordionRowView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputTurnTimelineView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputPromptAnchorRailView.swift"
  - "agentic-factoryTests/Features/AgentOutput/ViewModels/AgentOutputViewModelTests.swift"
  - "agentic-factoryUITests/Features/AgentOutput/AgentOutputUITests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:workspace.agent-output-timeline"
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
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.AgentOutput` (`module:feature.agent-output`)

## Responsibility
Provides the interactive, Event-Sourced agent conversation timeline (`AgentOutputView` & `AgentOutputViewModel`) occupying the flexible bottom area of `WorkspaceView` between `WorkspaceSectionDividerView` and `WorkspaceCheckoutSelectorView` / `PromptComposerView` (`AC-1 .. AC-10` of `contract:workspace.agent-output-timeline`).

## Clean Architecture Breakdown (`Domain` / `Core` / `Features`)
* **`Domain` Layer (`ConversationMessageModels.swift`, `ConversationContentParser.swift`):**
  * `ConversationMessageRole` (`.user`, `.agent`), `ConversationProcessKind` (`.thinking`, `.tool(AgentToolKind)`, `.externalHook(AgentHookEventKind)`, `.subagentSpawn`, `.custom(String)`), `ConversationStepExecutionStatus`, `ConversationAgentStepItem`, `ConversationUndoConfirmationState`, `ConversationMarkdownBlock`, and enriched `ConversationMessage`.
  * `ConversationContentParser`: parses Markdown paragraphs and fenced code blocks (`parseMarkdownBlocks`), extracts legacy `▸ [TOOL]` lines (`extractLegacyInlineToolSteps`), and computes fast line diff stats (`computeLineDiffStat`).
* **`Core/Components` Layer (`AgentProcessVisualMap.swift`, `AppAttachmentChipView.swift`, `AppRelativeTimeFormatter.swift`, `AppScrollEdgeFadeModifier.swift`):**
  * `AgentProcessVisualMap`: Open-Closed (`OCP`) declarative registry mapping every `ConversationProcessKind` (with `defaultFallback` for unknown/custom MCP tools) to leading tool icons, right-side activity icons, and theme accent colors (`AC-5`).
  * `AppAttachmentChipView`: Shared attachment chip component used in both `PromptComposerView` (with `×` removal) and `AgentOutputUserTurnBubbleView` (read-only with Finder context menu).
  * `AppRelativeTimeFormatter`: Shared relative timestamp (`now`, `2m`, `1h`) and step duration (`850ms`, `15s`, `1m 12s`) formatter.
* **`Features/AgentOutput` Layer (`SRP` Split Views & ViewModel):**
  * `AgentOutputViewModel`: Manages `messages`, user bubble expansion (`50% ↔ 80%`), `Worked for Xs` group collapse, step accordion expansion, `Confirm Undo` modal state, code block / message copy feedback, `userPromptAnchors`, and `scrollFadeState`.
  * `AgentOutputUserTurnBubbleView`: Right-aligned adaptive user bubble (`50%` compact with 4-line clamp & gradient mask ↔ `80%` expanded on click), attachment chip strip, and fixed-height (`20pt`) bottom-leading hover bar (`AC-1`, `AC-2`).
  * `AgentOutputConfirmUndoModalView`: Modal confirmation card (`Confirm Undo`) with `[✓] Revert file changes` checkbox, `Cancel`, and `Confirm ↵` (`AC-3`).
  * `AgentOutputProcessAccordionRowView`: Single-line (`26pt`) expandable step accordion reusing `AgentProcessVisualMap`, `AgentDiffLineStatsPairView` (`+N / -M`), and `.inspectorFileRowContextMenu` (`AC-5`, `AC-6`).
  * `AgentOutputTurnTimelineView` & `AgentOutputCodeBlockView`: Renders external script hooks, collapsible `Working...` $\rightarrow$ `Worked for Xs ⌄` group, and Markdown paragraphs + code block cards (`AC-4`, `AC-7`).
  * `AgentOutputPromptAnchorRailView` & `AgentOutputView`: Left-edge (`leading`) vertical prompt anchor dot-rail with `.help(anchor.firstLinePreview)` tooltips and `outputScrollerClearance` (`28pt`) scroller clearance (`AC-9`).

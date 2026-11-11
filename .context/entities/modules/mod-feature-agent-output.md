---
id: "module:feature.agent-output"
entityType: "Module"
title: "Agent Output Timeline Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-11"
superseded_by: null
tags: ["agent-output", "user-turn-bubble", "process-accordions", "checkpoint-undo", "anchor-rail", "markdown-blocks"]
source_files:
  - "agentic-factory/Features/AgentOutput/ViewModels/AgentOutputViewModel.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputUserTurnBubbleView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputConfirmUndoModalView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputProcessAccordionRowView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputTurnTimelineView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputPromptAnchorRailView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputInteractiveQuestionCardView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputCompactionDividerView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:workspace.agent-output-timeline"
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
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Agent Output Timeline Feature (`module:feature.agent-output`)

> Renders the interactive event-sourced conversation timeline with adaptive user bubbles, expandable ReAct tool accordions, checkpoint undo rollback, and prompt anchor navigation.

## 1. Architectural Responsibility
- Implements the `Features` conversation timeline occupying the main interactive area of `WorkspaceView` above the bottom input bar.
- Transforms per-agent `JSONL` session events into structured user turns, collapsible `Worked for Xs` process groups, tool step accordions, and Markdown blocks.
- Preserves per-agent timeline state across `[MA]` and `[SA-1..3]` switches and coordinates conversational plus filesystem checkpoint undo (`Confirm Undo`).

## 2. Key Subsystems & Types
- **`AgentOutputViewModel`** — `@MainActor @Observable` state machine managing turn items, user bubble expansion (`50% ↔ 80%`), step accordion toggles, undo confirmation, and prompt anchors.
- **`AgentOutputView` & `AgentOutputPromptAnchorRailView`** — Hosts the scrollable timeline alongside a leading vertical dot-rail that jumps directly to any user prompt turn.
- **`AgentOutputUserTurnBubbleView`** — Right-aligned adaptive user prompt card with 4-line compact clamping, attachment chips, and hover actions (`Copy`, `Undo to this point`).
- **`AgentOutputTurnTimelineView` & `AgentOutputCodeBlockView`** — Renders external script hook badges, collapsible `Working...` / `Worked for Xs` groups, and Markdown text with copyable code cards.
- **`AgentOutputProcessAccordionRowView`** — Single-line (`26pt`) expandable step row displaying cognitive (`[THK]`, `[DEC]`) and tool calls with `+N/-M` diff stats and file context menus.
- **`AgentOutputConfirmUndoModalView`** — Confirmation dialog allowing users to truncate conversation history and optionally revert workspace file changes to a prior turn.

## 3. Graph Relations
- **Implements / Exposes:** [[con-agent-output-interactive-timeline]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

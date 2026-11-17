---
id: "contract:workspace.agent-output-timeline"
entityType: "Contract"
title: "Agent Output Timeline Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-07"
superseded_by: null
tags: ["agent-output", "turn-timeline", "process-accordions", "checkpoint-undo", "visual-map", "anchor-rail", "jsonl-replay"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Agent Output Timeline Contract (`contract:workspace.agent-output-timeline`)

> Defines the interactive event-sourced conversation timeline with adaptive user bubbles, expandable tool accordions, checkpoint undo rollback, and lossless JSONL history replay.

## 1. Scope & Architectural Invariants
- Governs the multi-turn agent conversation stream, collapsible process execution groups, markdown code blocks, and leading prompt anchor rail.
- Enforces lossless full-text persistence in per-agent JSONL event logs while offloading only oversized tool payloads (`> 64 KB`) to content-addressed blobs.
- Keeps `Domain` models (`ConversationMessage`, `ConversationAgentStepItem`) pure `Foundation` value types, with shared visual descriptors in `Core` and timeline views in `Features`.

## 2. Acceptance Criteria
- **`AC-1` (Adaptive User Turn Bubble & Attachment Chips):** Right-aligned user messages size up to `50%` width in compact mode (`4` lines max) and expand to `80%` width on click, rendering attached `AgentArtifactItem` chips at the top.
- **`AC-2` (Zero-Jump Hover Action Bar):** Reserves a fixed `20pt` slot below each user bubble that fades in on hover with a relative timestamp, copy button, and checkpoint undo trigger.
- **`AC-3` (Confirm Undo Modal & Checkpoint Rollback):** Truncates conversation messages and `events-<agentCode>.jsonl` from the selected user turn onward, restores prompt text/attachments to the composer, and optionally reverts modified workspace files.
- **`AC-4` (Two-Level Agent Turn Timeline):** Surfaces external script hooks (`isExternalHook == true`) and groups per-turn thinking and tool steps under an expandable `Working...` / `Worked for Xs` header.
- **`AC-5` (Icon-Driven Process Visual Map):** Maps every `ConversationProcessKind` (`thinking`, tools, `externalHook`, `subagentSpawn`, `.custom`) to semantic leading and activity SF Symbols with an open-closed default fallback.
- **`AC-6` (Expandable Tool Accordions):** Renders `26pt` single-line step rows that expand on click to show monospaced `detailContent`, `+N / -M` diff stats, and Finder/path context menus.
- **`AC-7` (Structured Markdown & Code Block Cards):** Splits agent responses via `ConversationContentParser.parseMarkdownBlocks(from:)` into text paragraphs and copyable themed code block cards.
- **`AC-8` (Lossless Full-History Persistence):** Checkpoints ReAct steps and streaming chunks incrementally via `SessionEventStoring.upsertEvent(_:)` with zero message preview truncation across restarts.
- **`AC-9` (Prompt Anchor Rail & Scrollbar Clearance):** Places a dynamic prompt dot-rail along the leading edge and reserves `28pt` trailing scroller clearance so macOS scrollbars never overlap bubbles.
- **`AC-10` (Clean Architecture & Zero Magic Tokens):** Enforces single-responsibility files (`< 240` lines) and 100% centralized dimensions, symbols, localized strings, and accessibility IDs.

## 3. Key Protocols & Domain Types
- **`ConversationMessage`** — Value-type turn model holding message text, streaming status, attachments, external hook steps, and ReAct execution steps.
- **`ConversationAgentStepItem`** — Identifiable step descriptor recording `ConversationProcessKind`, file path, `AgentDiffLineStat`, duration, status, and detail output.
- **`ConversationContentParser`** — Pure domain parser splitting markdown text into `ConversationMarkdownBlock` segments and extracting legacy inline tool traces.
- **`AgentProcessVisualMap`** — Shared `Core` mapper resolving `ConversationProcessKind` into `AgentProcessVisualDescriptor` icons and theme accent colors.
- **`ConversationUndoConfirmationState`** — State contract driving the `Confirm Undo` modal and optional workspace file restoration.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-components]], [[mod-core-runtime]], [[mod-feature-agent-output]], [[mod-feature-prompt-composer]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

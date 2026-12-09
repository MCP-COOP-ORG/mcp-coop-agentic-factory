---
id: "flow:app.interactive-slash-and-learning"
entityType: "Workflow"
title: "Interactive /grill-me, /plan -> Proceed, /learn & /compact Workflow"
summary: "Human-in-the-loop workflow governing sticky Read-Only interviews and plans, KV-warm Proceed handoff, host-verified /learn persistence, and /compact."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["grill-me-interview", "plan-and-proceed", "zero-trust-learn", "session-compaction"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-feature-chat]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-harness]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---

# Interactive /grill-me, /plan -> Proceed, /learn & /compact Workflow

Human-in-the-loop workflow governing sticky Read-Only interviews and plans, KV-warm Proceed handoff, host-verified /learn persistence, and /compact.

## 1. Execution Pipeline
- **Step 1 (Composer Autocomplete & Sticky Read-Only Activation):** Typing `/` or `@` in `PromptNativeTextEditor` opens the non-activating `NSPanel` menu/submenu above the composer without stealing keyboard focus; submitting `/grill-me` or `/plan` auto-stops active voice recording, sets persistent `SessionStickySlashMode` (surfaced exclusively as a single dismissible `Read-Only` chip in `PromptComposerControlBarView`, with no duplicate top timeline banner), appends `<slash_command_directive read_only="true">` to the turn tail, and blocks mutating tools in `SlashCommandExecutionGate` across follow-up turns.
- **Step 2 (`/grill-me` Single-Question Card Loop & Auto-Exit):** Assistant emits `<grill_me_question>` JSON at turn end while open questions remain; `SlashCommandOutputExtractor` strips raw XML and `ChatInteractiveOverlayView` renders 1-click option buttons (`Recommended` highlighted) alongside free-form composer replies. When the turn succeeds with a non-empty final summary and no `<grill_me_question>`, the runtime automatically clears `activeStickyMode` and persists `.stickyModeChanged(mode: nil)` to `events-coordinator-1.jsonl`; LLM errors or `Stop` preserve the active mode for retry.
- **Step 3 (`/plan` Quarantine, Manual Dismissal & KV-Warm `Proceed`):** Assistant audits codebase/`.context/` and outputs a structured plan saved into `SessionArtifactStore` (`.plan`); clicking `Proceed`, running `/goal`, or clicking `×` on the composer chip clears `Sticky Read-Only` and persists `.stickyModeChanged(mode: nil)` so history replay never resurrects a dismissed mode, while keeping the `5m` server KV-cache prefix `100%` warm on `Proceed`.
- **Step 4 (`/learn` Host-Confirmed Persistence):** Assistant emits `<harness_learn_proposal>` JSON (never touching `.agents/` directly); user picks `Local (.agents/)` or `Global (~/.mcp-coop/config/)` in the review banner and clicks `Save`, invoking atomic `HarnessLearningWriter` + instant Harness and `/` palette refresh.
- **Step 5 (`/compact` Checkpoint Summarization):** `Thinking` summarizes conversation and branch state, records `.contextCompacted` in `events-coordinator-1.jsonl`, resets `Decision`/`Execution` branches and prefix cache to a clean baseline, and renders a `Context Compacted` divider while preserving scrollback above it.

## 2. Behavioral & Failure Guarantees
- **G1 (Sandbox Integrity Under `/learn`):** Agents never gain direct filesystem write access to `.agents/` or `~/.mcp-coop/config/`; slug sanitization, Scratch-local write blocking, and atomic persistence execute strictly in host code after explicit user confirmation.
- **G2 (Deterministic Checkpoint Reversibility):** Rolling back via `Undo` across `/plan`, `/grill-me`, or `/compact` turns deterministically restores prior sticky Read-Only state and pre-compaction timeline checkpoints.

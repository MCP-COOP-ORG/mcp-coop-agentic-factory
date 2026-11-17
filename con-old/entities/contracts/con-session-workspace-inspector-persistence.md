---
id: "contract:runtime.session-workspace-inspector-persistence"
entityType: "Contract"
title: "Session Workspace Persistence"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-07"
superseded_by: null
tags: ["session-manifest", "workspace-persistence", "model-toggle", "newest-first-logs", "jsonl-replay"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:sidebar.projects-conversations"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Session Workspace Persistence (`contract:runtime.session-workspace-inspector-persistence`)

> Governs per-conversation `Workspace` and `Inspector` state persistence in `manifest.json`, honest `[THK]`/`[DEC]`/`[EXC]` model toggle state without hidden fallback, and newest-first runtime logs.

## 1. Scope & Architectural Invariants
- Isolates `Workspace` tab selections, tile pin/drag ordering, prompt drafts, per-agent model chains, and `Inspector` filter/collapse states inside each conversation's `~/.mcp-coop/sessions/<sessionID>/manifest.json`.
- Enforces honest model toggle semantics in `[THK]`, `[DEC]`, and `[EXC]`: an explicit empty chain (`[]`) displays `Not Connected` (`Models (0)`) and never silently falls back to the global default model.
- Eliminates runtime mock logs in `Inspector -> Logs`, ordering real session JSONL log entries newest-first (`index 0`) for immediate visibility without scrolling.

## 2. Acceptance Criteria
- **`AC-1` (Honest Model Toggle Without Hidden Fallback):** Resolves `nil` module overrides to `[defaultModel]`, whereas toggling all models `OFF` stores an explicit `[]` override that shows `Not Connected` (`Models (0)`) and blocks hidden fallback.
- **`AC-2` (Per-Conversation Model Chain Isolation):** Persists per-agent `[THK]`/`[DEC]`/`[EXC]` overrides in `SessionWorkspaceSnapshot.moduleChainsByAgent` inside the active session's `manifest.json` without mutating other conversations.
- **`AC-3` (Full `Workspace` Snapshot in `AgentSessionManifest`):** Stores `selectedAgentCode`, `agentListSnapshot`, per-agent `SessionAgentWorkspaceSnapshot` (active tab, column tile orders/pins, `promptDraftText`), and `disabledHarnessIDsByAgent`.
- **`AC-4` (Full `Inspector` Snapshot & Newest-First Real Logs):** Starts `AgentLogsViewModel` with `[]` in runtime, inserts new logs at index `0` (`Newest-First`), and persists `SessionInspectorSnapshot` tab, filter, and group collapse state.
- **`AC-5` (Deterministic Conversation Switch & New Chat Reset):** Restores the target conversation's `Workspace` and `Inspector` snapshots, chat history, and JSONL logs on switch, while resetting new conversations to clean defaults.
- **`AC-6` (App Relaunch Restoration & Scratch Cleanup Guard):** Restores `lastActiveSessionID` (or fallback `workspace-scene-state.json`) on launch and protects `Scratch` sessions with `hasCustomWorkspaceOrInspectorState == true` from auto-deletion.
- **`AC-7` (Zero Magic Tokens & Layer Boundaries):** Keeps snapshot models in `Domain`, persistence orchestration in `Core/Runtime`, and view models in `Features`.

## 3. Key Protocols & Domain Types
- **`SessionWorkspaceSnapshot` & `SessionAgentWorkspaceSnapshot`** — Codable domain snapshots capturing per-session agent selection, tile ordering/pinning, prompt draft text, module chains, and disabled harness IDs.
- **`SessionInspectorSnapshot`** — Codable domain snapshot preserving active `Inspector` tab, sort/filter criteria, and collapsed directory/category sets.
- **`AgentSessionManifest`** — Per-session root manifest (`manifest.json`) embedding `workspaceSnapshot`, `inspectorSnapshot`, and `hasCustomWorkspaceOrInspectorState`.
- **`WorkspaceSceneStateStore`** — Fallback persistence store (`~/.mcp-coop/config/workspace-scene-state.json`) capturing pre-session workspace customizations.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-feature-workspace]], [[mod-feature-inspector]], [[mod-feature-agent-logs]], [[mod-feature-sidebar]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

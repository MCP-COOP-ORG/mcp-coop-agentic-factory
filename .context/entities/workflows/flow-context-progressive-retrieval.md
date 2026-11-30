---
id: "flow:app.context-progressive-retrieval"
entityType: "Workflow"
title: "Context Graph Scan, Progressive Retrieval & UI Projection"
summary: "End-to-end pipeline from @concurrent .context/ v3.0 scanning to Stage-0/1/2 agent retrieval, KV delta updates, and fractal UI inspection."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["context-pipeline", "progressive-zoom", "background-io"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-context]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-caching]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-execution]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration-context]]"
  - type: "USES"
    target: "[[con-context-graph-v3]]"
  - type: "USES"
    target: "[[con-context-graph-mission-map]]"
---

# Context Graph Scan, Progressive Retrieval & UI Projection

End-to-end pipeline from `@concurrent` `.context/` v3.0 scanning to Stage-0/1/2 agent retrieval, KV delta updates, and fractal UI inspection.

## 1. Execution Pipeline
- **Step 1 (Background Scan & Validation):** `OrchestrationActionPort` (wired via `LiveOrchestrationAndInspectorPorts`) triggers `WorkspaceContextGraphScanner` inside `@concurrent` helpers to parse YAML `v3.0` nodes, extract `#L` symbol anchors + `tech-stack-signatures.json` badges, validate all `7` integrity contours, order nodes via `CONTAINS` DFS, and compute token budgets.
- **Step 2 (Stage-0 Prompt Pinning & Hot Delta):** At session start (or cold `5m` KV window), `SystemHarnessPromptCompiler` injects the `treeDepth <= 2` `<context_graph_index>` map; if `.context/` changes while the `5m` prefix window is warm, `BranchPromptCacheCoordinator` appends a compact `<context_graph_delta>` to the turn tail instead of mutating `pinnedSystemPrompt`.
- **Step 3 (Stage-1 / Stage-2 On-Demand Zoom):** When the agent invokes `query_context(node_id, depth, include_ast)`, `QueryContextToolExecutor` returns `<project_context_slice>` with `<module_boundary>`, `<target_source_files>`, `<target_test_files>`, optional `#L` symbol skeletons (propagated from linked modules for `Contract`/`Workflow`), and Parent-Hub-guarded neighbors.
- **Step 4 (Reactive Store, Live Radar & Mission Map UI Projection):** `OrchestrationStore` publishes `ContextGraphSnapshot`, `ContextGraphProjectionEngine` scenes, and ephemeral `query_context` live pulses (via `AgentEventBus.subscribeContextQueryPulses()`, zero JSONL writes); `ContextGraphWidget` renders the interactive SIMD2 Barnes-Hut/Collide/Radial canvas with 3 lenses, hover tooltips, Node Passport popovers (`Open in Obsidian`, `Local Focus`, `@Mention`, `Pin`), and subagent scope filtering.
- **Step 5 (Automatic Debounced Mutation Re-Sync):** Session switches, `Scratch -> Project` promotions, agent `.fileChanged` mutations, file reverts, `Undo` rollbacks, and terminal activity trigger debounced `@concurrent` `.context/` re-scans in `RuntimeEventStreamBinder` without blocking `@MainActor`.

## 2. Behavioral & Failure Guarantees
- **G1 (Honest Empty Fallback):** Ephemeral `Scratch` sessions or missing/malformed `index.md` frontmatter deterministically yield `ContextGraphSnapshot.empty` without throwing errors or synthesizing mock nodes.
- **G2 (Role-Scoped Subagent Isolation):** Subagents run with `includesContextGraphIndex == false` and enforce `scopedContextNodeIDs` inside `QueryContextToolExecutor`, restricting root dumps and neighbor traversal to `target_context_nodes` within `maxScopedContextDepth`.

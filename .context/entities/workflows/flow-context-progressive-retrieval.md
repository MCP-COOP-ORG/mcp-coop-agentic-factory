---
id: "flow:app.context-progressive-retrieval"
entityType: "Workflow"
title: "Context Graph Scan, Progressive Retrieval & UI Projection"
summary: "End-to-end pipeline from background .context/ v3.0 scanning to Stage-0/1/2 agent retrieval and fractal UI inspection."
layer: "Composition"
status: "active"
updated_at: "2026-11-17"
tags: ["context-pipeline", "progressive-zoom", "background-io"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-context]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-execution]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration]]"
  - type: "USES"
    target: "[[con-context-graph-v3]]"
---
# Context Graph Scan, Progressive Retrieval & UI Projection

Coordinates non-blocking workspace graph hydration and three-stage progressive disclosure across engine and UI layers.

## 1. Execution Sequence (`ROUTES_TO`)
1. **`mod-engine-context`:** Resolves `.context/index.md`, parses YAML `v3.0` headers and `workspace` manifest, extracts live `#L` symbol anchors from `source_files`, validates all `7` integrity contours, orders nodes via `CONTAINS` DFS, and computes token estimates.
2. **`mod-engine-runtime-execution`:** Injects the compact `treeDepth <= 2` map at session start and serves on-demand `query_context(node_id, depth, include_ast)` slices (module boundary passport, source/test file lists, and `#L` symbol declarations) guarded against parent-hub supernode expansion.
3. **`mod-app-composition`:** Dispatches graph refreshes inside `@concurrent` background helpers via `LiveOrchestrationPort` without blocking the main thread.
4. **`mod-presentation-state`:** Publishes the immutable `ContextGraphSnapshot` inside `OrchestrationStore` for reactive observers.
5. **`mod-feature-orchestration`:** Renders the fractal `CONTAINS` tree indented by `treeDepth`, untracked-file banners, validation badges, and module boundary chips in `ContextGraphWidget`.

## 2. Hard Invariants & Failure Handling
- Scratch sessions or missing/invalid `index.md` frontmatter deterministically produce `ContextGraphSnapshot.empty` without throwing or synthesizing placeholder nodes.
- Subagent turns with `scopedContextNodeIDs` restrict `query_context` visibility to the seed nodes plus Parent-Hub-guarded reachable neighbors within `maxScopedContextDepth`.

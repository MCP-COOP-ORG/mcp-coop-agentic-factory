---
id: "con:engine-context.graph-v3"
entityType: "Contract"
title: "Context Graph v3.0 Scanning & Progressive Slice Contract"
summary: "Governs workspace context scanning, 7-contour validation, Stage-0 prompt projection, and Parent-Hub guarded XML slices."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
tags: ["context-contract", "progressive-disclosure", "spanning-tree"]
relations: []
---
# Context Graph v3.0 Scanning & Progressive Slice Contract

Defines the boundary invariants shared between `mod-domain-entities`, `mod-engine-context`, `mod-engine-runtime-execution`, and `mod-feature-orchestration`.

## 1. Architectural Role
- Establishes `ContextGraphSnapshot` as the single immutable in-memory representation of `.context/` across prompt assembly, tool execution, and inspector UI.
- Separates spanning-tree ownership (`Tier A`: `CONTAINS`) from logical cross-branch edges (`Tier B`: `IMPLEMENTS`, `USES`, `ROUTES_TO`, `SUPERSEDES`) by `relations[].type`, while wrapping every YAML `target` in `"[[stem]]"` so optional Obsidian renders the full architectural graph.

## 2. Hard Invariants & Boundaries
- Every node except `index.md` MUST have exact `CONTAINS` in-degree `1` (Lowest Common Ancestor placement); prose wikilinks inside Markdown bodies are forbidden.
- Scanner root discovery and untracked code detection are driven strictly by `index.md -> workspace` (`source_roots`, `test_roots`, `code_extensions`, `ignored_dirs`, `forbidden_tags`) with zero hardcoded repository paths.
- Obsidian synchronization is strictly optional and mutates `.obsidian/graph.json` only when `.obsidian/` already exists on disk.

## 3. Progressive Retrieval & Token Rules
- **Stage 0 (`<context_graph_index>`):** Emits only `treeDepth <= 2` nodes of kind `GraphIndex`, `System`, and top-level `Module` hubs; `workspace` config, submodules, contracts, workflows, decisions, and file lists consume `0` Turn-0 tokens.
- **Stage 1 / Stage 2 (`query_context`):** Expands downward along `CONTAINS` and laterally along `Tier B` relations while enforcing the **Parent-Hub Traversal Guard** (never climbing `CONTAINS` into `System`, `GraphIndex`, or parent `Module` hubs).

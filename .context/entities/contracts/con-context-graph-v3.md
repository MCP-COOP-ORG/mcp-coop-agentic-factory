---
id: "con:engine-context.graph-v3"
entityType: "Contract"
title: "Context Graph v3.0 Scanning & Progressive Slice Contract"
summary: "Governs workspace context scanning, 7-contour validation, <15ms lexical AST anchors, A/B graph mode, and Parent-Hub guarded XML slices."
layer: "Domain"
status: "active"
updated_at: "2026-11-30"
tags: ["context-contract", "progressive-disclosure", "spanning-tree", "ast-indexing"]
relations: []
---

# Context Graph v3.0 Scanning & Progressive Slice Contract

Governs workspace context scanning, 7-contour validation, `< 15 ms` lexical AST anchors, A/B graph mode, and Parent-Hub guarded XML slices.

## 1. Scope & Boundary
- Defines the immutable `ContextGraphSnapshot` contract shared across `mod-domain-entities`, `mod-engine-context`, `mod-engine-runtime-execution`, and `mod-feature-orchestration`.
- Separates spanning-tree ownership (`Tier A`: `CONTAINS`) from cross-branch relationships (`Tier B`: `IMPLEMENTS`, `USES`, `ROUTES_TO`, `SUPERSEDES`) by `relations[].type` while wrapping every YAML `target` in `"[[stem]]"` for full Obsidian graph parity.

## 2. Contract Guarantees
- **C1 (Workspace Manifest SSOT & 12-Contour Validation):** Root discovery and untracked file checks read strictly from `index.md -> workspace` (`source_roots`, `test_roots`, `code_extensions`, `ignored_dirs`, `forbidden_tags`) with zero hardcoded paths, enforcing `in-degree == 1` on `CONTAINS`, zero prose wikilinks, `<= 50` non-empty body lines, canonical headings, and zero ghost-symbol drift.
- **C2 (`< 15 ms` Lexical AST & Token Weighting):** `SwiftASTSymbolScanner` extracts top-level declarations and 1-based `#L<line>` anchors without external dependencies (ignoring comments/strings), while token weights (`markdownTokens`, `querySliceTokens`, `systemPromptIndexTokens`) use deterministic `UTF-8 byteLength / 4` estimation.
- **C3 (Stage-0 Turn-0 Map Budget):** `<context_graph_index>` emits only `treeDepth <= 2` hubs whose `entityType` is Turn-0 eligible (`GraphIndex`, `System`, top-level `Module`); leaf submodules, `Contract`s, `Workflow`s, `DecisionLog`s, `workspace` YAML, and file arrays consume `0` Turn-0 tokens.
- **C4 (Parent-Hub Traversal Guard, 60-Symbol Cap & `SHA-256` Read Cache):** `query_context(node_id, depth, include_ast)` expands downward (`CONTAINS` children) and laterally (`Tier B` incoming/outgoing edges), never climbing upward into parent `System`, `GraphIndex`, or `Module` supernodes, caps propagated AST symbols at `60`, and deduplicates repeated reads via `ToolOutputReadCacheStore`.
- **C5 (Runtime A/B `AgentContextGraphMode` Isolation):** Setting `AgentContextGraphMode == .disabled` omits `<context_graph_index>`, strips `query_context` from active LLM tools/prompts, and excludes `[CTX]` `@`-mentions while keeping the visual `ContextGraphWidget` inspector active.
- **C6 (Optional Non-Invasive Obsidian Sync):** `ObsidianGraphBridgeService` updates `.obsidian/graph.json` (`showArrow: true`, `showTags: false`, `showOrphans: false`, `6` color groups, readable label fade) strictly when `.obsidian/` already exists on disk.

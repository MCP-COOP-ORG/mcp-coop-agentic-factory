---
id: "contract:runtime.context-graph"
entityType: "Contract"
title: "In-Memory Context Graph & AST"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-07"
updated_at: "2026-11-07"
superseded_by: null
tags: ["context-graph", "swift-ast", "obsidian-bridge", "query-context", "graph-validation"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: In-Memory Context Graph & AST (`contract:runtime.context-graph`)

> Defines the in-memory `.context/` knowledge graph scanner, zero-dependency Swift AST symbol extractor, 4-point integrity validator, `query_context` tool, and hierarchical Workspace Context UI.

## 1. Scope & Architectural Invariants
- Parses `.context/index.md` and `.context/entities/{modules,contracts,decisions}/*.md` into an in-memory `ContextGraphSnapshot` enriched with live Swift AST declarations and validation statuses.
- Injects a compact `<context_graph_index>` XML map into the agent system prompt and exposes the native `query_context` tool for on-demand subgraph and AST skeleton retrieval.
- Renders a deduplicated 3-level hierarchy (`[INDEX]` at `0pt`, `[MOD]` at `10pt`, bound `[CON]` at `20pt`, and shared `[CON]`/`[DEC]` at `10pt`) inside `Workspace -> Context` with Obsidian graph synchronization.

## 2. Acceptance Criteria
- **`AC-1` (Honest Runtime & In-Memory `ContextGraphSnapshot`):** Removes static mock tiles from `Workspace -> Context`, displaying an empty column when `.context/` is absent and scanning all markdown nodes into `ContextGraphSnapshot` when present.
- **`AC-2` (Zero-Dependency Swift AST Scanner):** Extracts `struct`, `class`, `actor`, `enum`, `protocol`, `extension`, and `func` declarations with inheritance lists and 1-based `#L<line>` numbers in `< 15 ms` while ignoring comments and string literals.
- **`AC-3` (4-Point Graph Integrity Validator):** Detects `missingSourceFile` (`.error`), `brokenRelation` for unresolved YAML targets or markdown wikilinks (`.error`), `untrackedProjectFile` (`.warning` on `[INDEX]`), and `indexDrift` (`.warning` on `[INDEX]`).
- **`AC-4` (3-Level Deduplicated Hierarchy in `Workspace -> Context`):** Builds a visual tree via `WorkspaceContextTileTreeBuilder` using `10pt` indentation steps (`[INDEX]` -> `[MOD]` -> direct `[CON]`, followed by remaining `[CON]` and `[DEC]`).
- **`AC-5` (Context Tile Anatomy, Tech Stack & Validation Badges):** Displays `.checkmark`, `.warning`, or `.error` in `topAccessory`, single-line summary text in the `i` tooltip, 3 bottom chips (`Files`, `Relations`, `Symbols`) on entity nodes, and 4 bottom chips (`Nodes`, `Files`, `Symbols`, `Stack`) on `[INDEX]` powered by the declarative `WorkspaceTechStackScanner` (`tech-stack-signatures.json`).
- **`AC-6` (Automatic `<context_graph_index>` Prompt Injection):** Compiles `.projectContextGraphIndex` in `SystemHarnessPromptCompiler` into a compact XML directory of modules, contracts, decisions, and health counters.
- **`AC-7` (Native `query_context` Agent Tool):** Executes `query_context(node_id, depth, include_ast)` in `QueryContextToolExecutor`, returning a `<project_context_slice>` XML block with markdown bodies, `1..2` hop neighbors, and AST signatures.
- **`AC-8` (Bidirectional Obsidian Bridge):** Resolves canonical URIs and file stems interchangeably, auto-synchronizes `.context/.obsidian/graph.json` (`showArrow: true` and layer `colorGroups`), and supports `Open in Obsidian`.
- **`AC-9` (Reactive Coordinator Synchronization):** Re-scans the context graph automatically on session switch, `Scratch -> Project` promotion, tool file writes/edits, and terminal activity.
- **`AC-10` (Strict SRP & Token Centralization):** Keeps every parser, AST scanner, validator, and builder under `150` lines with all YAML/XML tokens centralized in `ContextGraphTokens`.

## 3. Key Protocols & Domain Types
- **`ContextGraphSnapshot` & `ContextGraphNodeDescriptor`** — Immutable domain models representing the full in-memory graph, per-node metadata, resolved relations, AST symbols, and validation issues.
- **`SwiftASTSymbolDescriptor`** — Value type capturing a parsed Swift declaration kind, symbol name, conformance types, relative file path, and 1-based line number.
- **`WorkspaceContextGraphScanning`** — Core runtime protocol implemented by `WorkspaceContextGraphScanner` to parse `.context/`, extract AST symbols, validate integrity, and sync Obsidian config.
- **`QueryContextToolExecutor`** — Read-only `AgentToolExecuting` implementation serving bounded `<project_context_slice>` XML subgraphs to the agent.
- **`WorkspaceContextTileTreeBuilder`** — Pure builder projecting `ContextGraphSnapshot` into deduplicated 3-level `InfoTileEntity` items for `Workspace -> Context`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-system-harness]], [[mod-core-runtime]], [[mod-core-components]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

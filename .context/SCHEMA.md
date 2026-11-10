---
id: "schema:context-graph"
entityType: "GraphSpecification"
version: "2.0.0"
updated_at: "2026-11-07"
---

# Universal Context Graph Specification & Agent Mutation Protocol (`SCHEMA.md`)

This document defines the portable, language-agnostic schema, validation invariants, and mutation protocol for the project's **Graph-of-Thought (GoT)** knowledge and code context graph. Every AI coding agent, runtime parser, and developer MUST follow this specification so the graph remains 100% compatible with:
1. **In-Memory Runtime Context Graph & AST Symbol Indexing** (deterministic parsing, lexical/AST declaration extraction, and 4-contour integrity validation),
2. **Progressive ReAct Context Retrieval** (`<context_graph_index>` XML system prompt map + on-demand `query_context(node_id, depth, include_ast)` tool),
3. **Obsidian Graph View** (`[[wikilink]]` resolution, `.obsidian/graph.json` color groups, and `obsidian://open?path=` deep links),
4. **Property Graph / GraphRAG Ingestion** (`Neo4j`, `FalkorDB`, `Graphiti`, `GQL` / `Cypher`).

---

## 1. Multi-Root Discovery & Directory Topology

### 1.1. Canonical Context Root Resolution Order
When opening any repository, the runtime scanner resolves the active context directory by checking the following industry-standard relative paths in strict priority order, selecting the first directory that contains a valid `index.md`:
1. `.context` *(Primary Context-Graph standard)*
2. `.mcp-coop/context` *(Colocated inside `.mcp-coop` harness root)*
3. `.agents/context` *(Colocated inside AAIF `.agents` root)*
4. `docs/context` *(Documentation-first repositories & Obsidian vaults)*
5. `context` *(Visible top-level context folder)*

### 1.2. Directory Structure
```text
<context-root>/
├── index.md                         # Root GraphIndex vertex (MUST have valid YAML frontmatter)
├── SCHEMA.md                        # This universal specification & mutation protocol
├── .obsidian/
│   └── graph.json                   # Auto-synchronized Obsidian Graph View config (showArrow, colorGroups)
└── entities/
    ├── modules/                     # Architectural module nodes (mod-<layer>-<name>.md)
    ├── contracts/                   # Protocol, API & SDD contract nodes (con-<domain>-<name>.md)
    └── decisions/                   # Consolidated domain/date decision logs (dec-<YYYY-MM-DD>-<topic>.md)
```

### 1.3. Anti-Bloat Rules (Zero File Explosion)
1. **No Micro-File Fragmentation:** Group cohesive source files belonging to the same architectural module into a single `Module` node (`mod-*.md`). Never create one context node per source file.
2. **Consolidated Decision Logs:** Do **NOT** create dozens of tiny numbered ADR files. Group architectural decisions by **Date + Architectural Scope** (`dec-YYYY-MM-DD-<scope>.md`), storing individual decision records as structured sub-entries.

---

## 2. Strict YAML Frontmatter Schema (Zero-Fallback Property Graph Standard)

Every graph node — **including the root `index.md` AND every file inside `entities/**/*.md`** — MUST start with a closed YAML frontmatter block (`--- ... ---`). Nodes missing required frontmatter fields (`id`, `entityType`, `title`, `layer`) are **strictly rejected** by the parser (zero silent fallbacks).

### 2.1. Root `index.md` Frontmatter Template (`GraphIndex`)
```yaml
---
id: "graph:index"                        # Canonical Root Primary Key URI
entityType: "GraphIndex"                 # Root index vertex type
title: "index.md"                        # Root display title
layer: "CrossCutting"                    # Root architectural layer
status: "active"                         # active | deprecated | superseded
valid_from: "2026-10-01"
updated_at: "2026-11-07"
superseded_by: null
tags: ["architecture-map", "entry-point"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "[[dec-2026-10-01-foundation-architecture]]"
---
```

### 2.2. Entity Node Frontmatter Template (`entities/{modules,contracts,decisions}/*.md`)
```yaml
---
id: "module:core.sandbox"                # Primary Key URI: <type>:<namespace>.<name>
entityType: "Module"                     # Allowed: GraphIndex | Module | Contract | DecisionLog | DomainEntity
title: "Process & Filesystem Sandbox"    # Human/AI readable node name
layer: "Core"                            # Allowed: AppShell | Core | Domain | Features | Tests | CrossCutting
status: "active"                         # Bi-temporal status: active | deprecated | superseded
valid_from: "2026-10-01"                 # ISO-8601 date when this node/state became valid
updated_at: "2026-11-07"                 # ISO-8601 date of last modification
superseded_by: null                      # URI of replacing node if status == "superseded"
tags: ["seatbelt", "worktree", "sha256"] # High-selectivity capability/domain tags ONLY
source_files:                            # Repository-relative source file paths owned by this node
  - "src/core/sandbox/path_canonicalizer.ext"
  - "src/core/sandbox/process_runner.ext"
relations:                               # Directed typed edges (URI or [[wikilink]])
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox-boundary"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-01.security-model"
---
```

### 2.3. Tag Hygiene Rule (High-Selectivity Only)
* **`tags` MUST describe specific capabilities, protocols, or domain concepts** that distinguish this node from others (e.g., `["oauth2", "keychain", "rate-limit"]` or `["worktree", "diff-hunk", "revert"]`).
* **NEVER use repository-wide technology stack labels** (such as `"swift"`, `"typescript"`, `"python"`, `"rust"`, `"macos"`, `"linux"`, `"web"`) that apply to the entire project—global stack tags have zero filtering selectivity and pollute graph search and Obsidian tag groups.

---

## 3. Closed Ontology (Allowed Enumerations)

To guarantee deterministic runtime validation, 3-level UI hierarchy rendering (`[INDEX]` $\rightarrow$ `[MOD]` $\rightarrow$ `[CON]`), and Cypher / GQL / MCP compatibility, agents MUST ONLY use the following identifiers:

### 3.1. `entityType` Values
| `entityType`   | UI Badge  | URI Prefix  | File Stem / Prefix | Description                                                                                                       |
| :------------- | :-------- | :---------- | :----------------- | :---------------------------------------------------------------------------------------------------------------- |
| `GraphIndex`   | `[INDEX]` | `graph:`    | `index`            | Root entry-point node (`index.md`) anchoring the entire context graph at Level `0`.                               |
| `Module`       | `[MOD]`   | `module:`   | `mod-`             | Cohesive group of source files forming an architectural module or test suite at Level `1`.                        |
| `Contract`     | `[CON]`   | `contract:` | `con-`             | SDD specification, interface/protocol, or cross-module boundary at Level `2` (under parent `[MOD]`) or Level `1`. |
| `DecisionLog`  | `[DEC]`   | `decision:` | `dec-`             | Consolidated architectural decisions (ADRs) grouped by date and domain scope at Level `1`.                        |
| `DomainEntity` | `[DOM]`   | `domain:`   | `dom-`             | Pure business domain models and invariants inside the Domain layer at Level `1`.                                  |

### 3.2. `layer` Values (with Deterministic Sort Order)
1. `AppShell` (`sortOrder = 0`) — Application entry point, process bootstrap, window/server lifecycle, root composition.
2. `Core` (`sortOrder = 1`) — Shared infrastructure: persistence, networking, security sandbox, runtime engine, reusable primitives.
3. `Domain` (`sortOrder = 2`) — Pure business entities, value objects, domain contracts, and core invariants (zero framework coupling).
4. `Features` (`sortOrder = 3`) — User-facing feature modules, workflows, view-models/controllers, and presentation slices.
5. `Tests` (`sortOrder = 4`) — Automated unit, integration, and end-to-end verification suites.
6. `CrossCutting` (`sortOrder = 5`) — Root graph index, architecture-wide decision logs, and global specifications.

### 3.3. Directed Edge Types (`relations[].type`) & Dual Addressing
* `DEPENDS_ON` — Source node imports or invokes target node (`Module -> Module` or `Module -> Contract`).
* `EXPOSES` — Source module defines and publishes target contract (`Module -> Contract`).
* `IMPLEMENTS` — Source module provides concrete implementation of target contract (`Module -> Contract`).
* `GOVERNED_BY` — Source module or contract obeys architectural rules in target decision log (`Module/Contract -> DecisionLog`).
* `TESTED_BY` — Source module is verified by target test module (`Module -> Module`).
* `SUPERSEDES` — New decision or node replaces an older one (`DecisionLog -> DecisionLog`).

> **Dual Addressing & Obsidian Interoperability:**
> `relations[].target` accepts either a canonical URI (`"contract:runtime.sandbox-boundary"`) or an Obsidian file-stem wikilink (`"[[con-runtime-sandbox-boundary]]"`). In addition, any `[[mod-...]]`, `[[con-...]]`, `[[dec-...]]`, or `[[dom-...]]` wikilinks in the Markdown body are automatically indexed into the runtime edge graph so Obsidian Graph View renders directed arrows (`showArrow: true`) across all linked entities.

---

## 4. Runtime AST Indexing & 4-Contour Integrity Validation

Whenever the workspace loads or source files change, the runtime context engine validates the graph across four automated contours:

1. **`missingSourceFile` (`ERROR` on node):** A relative path listed in `source_files` does not exist on disk (`<path> [MISSING]`).
2. **`brokenRelation` (`ERROR` on node):** A target URI or `[[wikilink]]` in `relations` or Markdown body does not resolve to any existing node in the graph (`<target> [BROKEN]`).
3. **`untrackedProjectFile` (`WARNING` on `[INDEX]`):** A production source file in the repository is not registered in the `source_files` array of any `Module` (`[UNTRACKED] <path>`).
4. **`indexDrift` (`WARNING` on `[INDEX]`):** A valid entity node in `entities/` is not referenced in `index.md` (`[UNINDEXED] <node-id>`).

For every existing source file listed in `source_files`, the runtime AST scanner extracts top-level and member declarations (types, interfaces/protocols, actors/classes, functions) with inheritance/conformances and 1-based `#L` line anchors (`<kind> <Name>: <Conformances> (#L<line>)`).

---

## 5. Bi-Temporal Mutation & Agent Retrieval Protocol

### 5.1. How Agents Consume the Graph (`Progressive Disclosure`)
1. **System Prompt Map (`<context_graph_index>`):** At the start of a turn, the agent reads the compact `<context_graph_index>` XML block injected into the system prompt (listing each node's `id`, `kind`, `layer`, `title`, `files` count, and validation `status`).
2. **On-Demand Subgraph & AST Slice (`query_context`):** Instead of running broad file searches or reading dozens of files, the agent calls `query_context(node_id: "<id-or-stem>", depth: 1, include_ast: true)` to retrieve the target node's Markdown specification, its 1st/2nd-degree neighbors, its validated `source_files`, and its AST symbol signatures with `#L` line numbers.

### 5.2. How Agents Mutate the Graph
Whenever an AI agent modifies project structure, adds/removes files, introduces a contract, or makes an architectural trade-off:
1. **Adding/Removing/Moving a Source File:**
   * Update the `source_files` array and `updated_at` field in the corresponding `entities/modules/mod-*.md` node so `untrackedProjectFile` and `missingSourceFile` remain at `0`.
2. **Creating a New Module or Feature:**
   * Create `entities/modules/mod-<layer>-<name>.md` with a complete Section 2.2 YAML frontmatter block and Obsidian `[[wikilinks]]` in the body.
   * Register the `[[mod-<layer>-<name>]]` link in `index.md` so `indexDrift` remains at `0`.
3. **Creating or Changing a Cross-Module Contract:**
   * Create or update `entities/contracts/con-<domain>-<name>.md`, wire `EXPOSES` / `IMPLEMENTS` edges to the parent `Module`, and link it in `index.md`.
4. **Recording or Updating Architectural Decisions (Bi-Temporal Rule):**
   * Add new decisions to `dec-YYYY-MM-DD-<scope>.md`.
   * **Never silently delete a past architectural rule that was reversed.** Mark the superseded decision entry as `status: "superseded"` with `superseded_by: "<new-decision-id>"` so agents always retain historical context.

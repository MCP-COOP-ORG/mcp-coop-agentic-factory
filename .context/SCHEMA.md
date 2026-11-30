---
id: "schema:context-graph"
entityType: "GraphSpecification"
version: "3.0.0"
updated_at: "2026-11-17"
---

# Universal Context Graph Specification v3.0 (`SCHEMA.md`)

Language- and framework-agnostic ontology, spanning-tree topology, token-budget rules, and validation invariants for software architecture knowledge graphs. Designed simultaneously for:
1. **Obsidian Graph View (Optional Viewer)** — complete visual architecture graph showing every `CONTAINS`, `IMPLEMENTS`, `USES`, `ROUTES_TO`, and `SUPERSEDES` link with wide force-directed spacing, zero prose-link noise, and zero tag-node clutter.
2. **AI Coding Agents** — 3-stage progressive disclosure (`~300` tokens at Turn 0), strict `CONTAINS` spanning-tree hierarchy (`in-degree == 1`), Parent-Hub guarded port/flow traversal, machine-readable module boundaries, and live AST `#L` symbol anchors.

> **Portability Rule:** This `SCHEMA.md` file is a constant universal standard and MUST NOT be modified with repository-specific paths, languages, or module names. All repository-specific paths, file extensions, and top-level branches are declared exclusively inside `index.md`.

---

## 1. Directory Topology & Granularity Rules

### 1.1. Canonical Context Root Resolution
The runtime scanner resolves the active context directory in strict priority order (selecting the first directory containing `index.md`):
1. `.context` *(Primary standard)*
2. `.mcp-coop/context`
3. `.agents/context`
4. `docs/context`
5. `context`

### 1.2. Directory Layout
```text
<context-root>/
├── index.md                         # Level 0: Root GraphIndex & workspace manifest
├── SCHEMA.md                        # This universal v3.0 specification (immutable across repos)
├── .obsidian/
│   └── graph.json                   # Enforced radial graph config (showArrow: true, showTags: false, showOrphans: false)
└── entities/
    ├── systems/                     # Level 1: Top-level architectural branches (sys-*.md)
    ├── modules/                     # Level 2–3: Build-unit hubs & focused submodules (mod-*.md)
    ├── contracts/                   # Leaf static interfaces, ports & data schemas (con-*.md)
    ├── workflows/                   # Cross-module execution & event pipelines (flow-*.md)
    └── decisions/                   # Scoped Architecture Decision Logs (dec-*.md)
```

### 1.3. Fractal Granularity & Token-Budget Rules
1. **3–7 Branching Rule:** Every container node (`GraphIndex`, `System`, parent `Module`) SHOULD branch into `3–7` direct `CONTAINS` children (hard ceiling: `10`).
2. **Build-Unit Hub vs. Submodule Decomposition (`<= 64` Source Files):**
   - **Small Build Unit (`<= 15` source files):** Modeled as a single leaf `Module` owning its `source_files`, `test_files`, and leaf `con-*`/`dec-*`/`flow-*` nodes directly.
   - **Large Build Unit (`> 15` source files):** Modeled as a **Parent `Module` Hub** (`source_files: []`, `test_files: []`, defines unit-level boundary constraints) that branches via `CONTAINS` into focused **Submodule `Module`s** (hard ceiling `64` files per leaf node).
3. **Exclusive File Ownership & Inline Tests:**
   - Every tracked production file under `workspace.source_roots` MUST belong to `source_files` of **exactly one** leaf `Module`.
   - Every tracked test file under `workspace.test_roots` MUST belong to `test_files` of the `Module` it verifies. Separate `mod-tests-*` graph nodes are **forbidden**.
4. **50-Line Markdown Body Budget:**
   - A node's Markdown body MUST NOT exceed **`50` non-empty lines** (`<= 400` BPE tokens).
   - Body bullets MUST describe only **Architectural Role**, **Hard Invariants / Boundaries**, and **State / Data Rules**.
   - **Never list class, type, or function signatures in Markdown prose** — the runtime AST scanner extracts declarations and `#L` line anchors automatically from `source_files`.

---

## 2. Closed Ontology (`entityType`, `layer`, and Edge Rules)

### 2.1. `entityType` (6 Closed Kinds)

| `entityType` | Badge | ID Format | File Path & Prefix | Role in Hierarchy |
| :--- | :---: | :--- | :--- | :--- |
| `GraphIndex` | `[INDEX]` | `graph:index` | `index.md` | Single Level-0 center and project manifest. Branches only into top-level `System` hubs and global `DecisionLog`s. |
| `System` | `[SYS]` | `sys:<name>` | `entities/systems/sys-<name>.md` | Level-1 architectural contour grouping cohesive build units of one layer or bounded subsystem. |
| `Module` | `[MOD]` | `mod:<scope>.<name>` | `entities/modules/mod-<name>.md` | Level-2 package/target/service hub or Level-3 submodule owning `source_files`, `test_files`, and boundary rules. |
| `Contract` | `[CON]` | `con:<scope>.<name>` | `entities/contracts/con-<name>.md` | Static boundary specification: interface/protocol, hexagonal port, API/wire schema, or security policy. |
| `Workflow` | `[FLOW]` | `flow:<scope>.<name>` | `entities/workflows/flow-<name>.md` | Dynamic multi-step runtime call or event pipeline traversing multiple modules. |
| `DecisionLog` | `[DEC]` | `dec:<YYYY-MM-DD>.<topic>` | `entities/decisions/dec-<YYYY-MM-DD>-<topic>.md` | Consolidated ADR log attached to the Lowest Common Ancestor (`Module`, `System`, or `GraphIndex`) of its scope. |

### 2.2. Universal Architectural Layers (`layer`)

| `layer` Value | `sortOrder` | Universal Clean / Hexagonal Meaning |
| :--- | :---: | :--- |
| `Domain` | `0` | Pure business entities, value objects, domain errors, ports, and foundational utilities (`0%` UI/ORM/transport coupling). |
| `Infrastructure` | `1` | Headless runtime engines, background workers/actors, sandboxes, storage/network adapters, parsers, and external SDK clients. |
| `Presentation` | `2` | Shared reactive state stores, design system tokens/primitives, localization, and layout shells (`0%` direct `Infrastructure` coupling). |
| `Features` | `3` | User-facing vertical feature modules, views/controllers, or inbound API/CLI slices consuming `Presentation` / `Domain` ports. |
| `Composition` | `4` | Process entry point, bootstrap lifecycle, dependency injection root, live port adapters, and cross-layer event binders. |
| `CrossCutting` | `5` | Root `index.md` and repository-wide `DecisionLog`s. |

### 2.3. Two-Tier Directed Edge System (Spanning Tree vs. Cross-Branch Graph)

Every edge in YAML `relations` uses `"[[<file-stem>]]"` wikilink brackets so optional Obsidian Graph View renders the complete architectural graph, while AI traversal distinguishes **Tier A (Ownership Spanning Tree)** from **Tier B (Logical Cross-Edges)** strictly by `relations[].type`:

| Tier | `relations[].type` | Allowed `Source -> Target` | Mandatory `target` Syntax | Drawn in Obsidian? | Traversable by AI `query_context`? | Exact Semantics |
| :---: | :--- | :--- | :--- | :---: | :---: | :--- |
| **A** | `CONTAINS` | `GraphIndex -> System \| DecisionLog`<br>`System -> Module \| Workflow \| DecisionLog`<br>`Module -> Module \| Contract \| Workflow \| DecisionLog` | `"[[<file-stem>]]"` | **YES** *(Tree Spine)* | **YES** *(Parent $\rightarrow$ Child)* | Strict ownership tree. Every node except `index.md` MUST have **exact `CONTAINS` in-degree = `1`** (Lowest Common Ancestor rule). A `Module` containing a `Contract` is its canonical owner/definer. |
| **B** | `IMPLEMENTS` | `Module -> Contract` | `"[[<file-stem>]]"` | **YES** | **YES** *(Bidirectional)* | Concrete adapter/service implements an interface or port owned by another module. |
| **B** | `USES` | `System -> System`<br>`Module -> Module \| Contract`<br>`Workflow -> Module \| Contract` | `"[[<file-stem>]]"` | **YES** | **YES** *(Bidirectional)* | Direct compile-time or port dependency across sibling/layer boundaries. |
| **B** | `ROUTES_TO` | `Workflow -> Module \| Contract` | `"[[<file-stem>]]"` | **YES** | **YES** *(Ordered steps)* | Ordered runtime execution or event hop sequence from entry trigger to final sink. |
| **B** | `SUPERSEDES` | `DecisionLog -> DecisionLog` | `"[[<file-stem>]]"` | **YES** | **YES** *(Lineage)* | Marks a newer `DecisionLog` as replacing an older `DecisionLog`. |

### 2.4. Five Hard Anti-Spaghetti Rules
1. **Lowest Common Ancestor (LCA) Placement:**
   - Module-specific `con-*`, `flow-*`, and `dec-*` hang via `CONTAINS` on that `mod-*`.
   - Layer-shared contracts/flows/decisions hang via `CONTAINS` on their `sys-*`.
   - End-to-end application flows bridging multiple layers hang via `CONTAINS` on the `Composition` system branch (or `index.md` if no `Composition` system exists).
2. **Zero `[[wikilinks]]` in Markdown Prose:** Writing `[[...]]` anywhere outside YAML `relations[].target` is **strictly forbidden**. Reference other nodes in prose using inline code spans (e.g., `` `mod-runtime-kernel` ``).
3. **Zero Supernode Spam to `Domain` or Global ADRs:** Leaf `Module`s MUST NOT declare repetitive `USES` edges to foundational `Domain` value types or root `DecisionLog`s. Layer-level DAG rules (`sys-features -> sys-presentation`, `sys-infrastructure -> sys-domain`) are declared **once** on `System` nodes.
4. **Zero Transitive Redundancy:** Do not add `A -> USES -> C` if `A` only reaches `C` indirectly through `B`, and never add `USES` between a parent node and its own `CONTAINS` child.
5. **Clean Obsidian Graph Config (`.obsidian/graph.json`):** `showArrow: true`, `showTags: false`, `showOrphans: false`, with `6` `colorGroups` mapped by folder (`index.md`, `systems`, `modules`, `contracts`, `workflows`, `decisions`).

---

## 3. Strict YAML Frontmatter Schemas

Every `.md` node (except `SCHEMA.md`) MUST start with a closed `---` YAML frontmatter block. Missing required keys or unknown enum values fail parsing immediately (zero silent fallbacks).

### 3.1. `GraphIndex` (`index.md`) — With Project `workspace` Manifest
```yaml
---
id: "graph:index"
entityType: "GraphIndex"
title: "<Project Name> — Architecture Context Index"
summary: "One-line architectural identity of the repository."
layer: "CrossCutting"
status: "active"
updated_at: "2026-11-17"
tags: ["architecture-map"]
workspace:                               # Project-specific scanner & validator manifest (0 prompt tokens)
  source_roots: ["src", "packages"]
  test_roots: ["tests", "e2e"]
  code_extensions: [".ts", ".py", ".rs", ".go", ".swift"]
  ignored_dirs: ["dist", "build", "vendor"]
  forbidden_tags: ["typescript", "python"]
relations:
  - type: "CONTAINS"
    target: "[[sys-domain]]"
  - type: "CONTAINS"
    target: "[[dec-2026-11-17-core-architecture]]"
---
```

### 3.2. `System` (`entities/systems/sys-*.md`)
```yaml
---
id: "sys:infrastructure"
entityType: "System"
title: "Headless Runtime & Storage Infrastructure"
summary: "Background execution engine, sandbox boundaries, storage adapters, and external protocol clients."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
tags: ["background-runtime", "zero-trust"]
relations:
  - type: "CONTAINS"
    target: "[[mod-runtime-engine]]"
  - type: "USES"
    target: "[[sys-domain]]"
---
```

### 3.3. `Module` (`entities/modules/mod-*.md`) — With Universal Boundary Passport
```yaml
---
id: "mod:runtime.mcp"
entityType: "Module"
title: "MCP Client Pool & OAuth 2.1"
summary: "Manages external MCP client sessions, transports, and PKCE authorization."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "runtime-engine"                   # Build target, package, crate, or service name
execution: "background-actor"            # Concurrency/execution model (e.g., nonisolated, main-thread, async-worker, pure)
visibility: "package"                    # Export scope (e.g., private, internal, package, public)
constraints: ["zero-ui-imports"]         # Hard architectural guardrails enforced in this module
allowed_deps: ["mcp-sdk"]                # Permitted external third-party SDKs/drivers ([] if none)
tags: ["mcp-client", "oauth2-pkce"]      # 1–4 high-selectivity domain tags (never workspace.forbidden_tags)
source_files:                            # Empty [] ONLY on parent module hubs; 1–64 paths on leaf modules
  - "packages/runtime-engine/mcp/session_pool.ext"
test_files:                              # Automated test files verifying this module
  - "tests/runtime-engine/mcp/session_pool_test.ext"
relations:
  - type: "CONTAINS"
    target: "[[con-mcp-transport]]"
  - type: "USES"
    target: "[[mod-keychain-store]]"
---
```

### 3.4. `Contract` (`con-*.md`) & `Workflow` (`flow-*.md`)
```yaml
---
id: "flow:composition.prompt-turn"       # "con:<scope>.<name>" | "flow:<scope>.<name>"
entityType: "Workflow"                   # Contract | Workflow
title: "End-to-End Prompt Execution Pipeline"
summary: "Routes user input from feature UI through state port and live adapter to background runtime stream."
layer: "Composition"
status: "active"
updated_at: "2026-11-17"
tags: ["turn-lifecycle", "event-stream"]
relations:
  - type: "ROUTES_TO"                    # Ordered execution hops (for Workflow); USES / IMPLEMENTS if needed
    target: "[[mod-feature-chat]]"
  - type: "ROUTES_TO"
    target: "[[mod-chat-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-composition-adapters]]"
  - type: "ROUTES_TO"
    target: "[[mod-runtime-kernel]]"
---
```

### 3.5. `DecisionLog` (`entities/decisions/dec-*.md`) — With Granular ADR Status
```yaml
---
id: "dec:2026-11-17.core-architecture"
entityType: "DecisionLog"
title: "Core Hexagonal & Module Boundary Decisions"
summary: "Governs layer isolation, port contracts, and dependency direction across build units."
layer: "CrossCutting"
status: "active"                         # File-level: active | deprecated | superseded
superseded_by: null
updated_at: "2026-11-17"
tags: ["hexagonal-ports", "module-dag"]
decisions:                               # Granular per-ADR lifecycle tracking
  - id: "DEC-2026-11-17-01"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-10-01-02"
    status: "superseded"
    superseded_by: "DEC-2026-11-17-01"
relations:
  - type: "SUPERSEDES"
    target: "[[dec-2026-10-01-legacy-architecture]]"
---
```

### 3.6. Canonical Markdown Body Authoring Standard (`<= 50` Non-Empty Lines)
Every node body MUST stay `<= 50` non-empty lines, contain `0` prose `[[wikilinks]]`, and **never** duplicate class/method signature lists (which `query_context(include_ast: true)` extracts live from code). Use these exact high-signal structures:
- **`System` / `Module` (`sys-*.md`, `mod-*.md`):** `## 1. Architectural Role`, `## 2. Hard Invariants & Boundaries`, and `## 3. State & Data Rules`.
- **`Contract` (`con-*.md`):** `## 1. Scope & Boundary` (producers/consumers) followed by `## 2. Contract Guarantees` using numbered semantic rules (`- **C1 (<Invariant Name>):** ...`) specifying concrete wire formats, XML envelopes, numeric thresholds/limits, and security boundaries.
- **`Workflow` (`flow-*.md`):** `## 1. Execution Pipeline` (`- **Step 1..N (<Stage Name>):** ...` matching `ROUTES_TO` hops) followed by `## 2. Behavioral & Failure Guarantees` (`- **G1..Gn (<Guarantee Name>):** ...` covering rollback, cancellation, fallback, and isolation invariants).
- **`DecisionLog` (`dec-*.md`):** `## DEC-YYYY-MM-DD-NN: <Decision Title>` entries with `- **Why:**` (problem/trade-off) and `- **Decision:**` (architectural rule).
- **Backtick Symbol Rule:** Backticked `PascalCase` identifiers (length `>= 4`) outside fenced code blocks are reserved strictly for real declared code symbols, source files, build targets, or standard platform/SDK/ontology terms. Write abstract architectural concepts, UI labels, statuses, and prose terms in plain text or quotes (`"..."`) rather than backticks so automated ghost-symbol drift checks remain exact.

---

## 4. 3-Stage Progressive AI Retrieval Protocol (`query_context`)

To minimize prompt token burn and prevent attention dilution, the runtime exposes the graph in **three progressive zoom stages**:

1. **Stage 0 — Turn-0 System Prompt Map (`<context_graph_index>`, `~250–350` tokens):**
   - Injected at session start when context graph mode is enabled; `workspace` YAML config is stripped (`0` prompt tokens).
   - Lists **ONLY Level 0 (`GraphIndex`), Level 1 (`System`s), and Level 2 (top-level `Module` hubs)** with `id`, `layer`, `execution`, and 1-line `summary`.
   - Submodules, `Contract`s, `Workflow`s, `DecisionLog`s, file paths, and AST symbols are **omitted** at Turn 0.
2. **Stage 1 — Branch / Hub Zoom (`query_context(node_id: "<sys-or-parent-mod>", depth: 1, include_ast: false)`):**
   - Returns the node's boundary passport (`unit`, `execution`, `visibility`, `constraints`, `allowed_deps`), Markdown invariants, direct `CONTAINS` children with `summary`, and direct Tier-B edges (`USES`, `IMPLEMENTS`).
3. **Stage 2 — Leaf Implementation Zoom (`query_context(node_id: "<leaf-mod-or-flow-or-con>", depth: 1, include_ast: true)`):**
   - Returns the node's Markdown body, exact `source_files` + `test_files`, live AST declarations with `#L<line>` anchors (for `Contract`/`Workflow`, propagates AST from connected `Module`s up to `60` symbols), and 1-hop typed neighbors.
   - **Parent-Hub Traversal Guard:** Neighbor expansion moves **downward** (`CONTAINS` children) and **laterally** (incoming/outgoing `IMPLEMENTS`, `USES`, `ROUTES_TO`, `SUPERSEDES`), **never climbing up `CONTAINS` into parent `System`/`GraphIndex` hubs** to pull unrelated sibling modules.

---

## 5. 12-Contour Deterministic Integrity Validation

The context validator enforces zero drift across twelve automated checks configured by `index.md -> workspace`:

1. **`missingFile` (`ERROR`):** Any path in `source_files` or `test_files` does not exist on disk.
2. **`brokenRelation` (`ERROR`):** Any `relations[].target` fails to resolve to a valid node in the snapshot.
3. **`spanningTreeViolation` (`ERROR`):**
   - Any node other than `index.md` has `CONTAINS` in-degree `!= 1` (`0` = orphan, `> 1` = multi-parent diamond);
   - A cycle exists in `CONTAINS`;
   - Any `relations[].target` omits `"[[stem]]"` wikilink brackets.
4. **`forbiddenBodySyntaxOrBloat` (`ERROR` / `WARNING`):**
   - `ERROR` if Markdown body contains any `[[...]]` wikilink or `tags` include any entry from `workspace.forbidden_tags`;
   - `WARNING` if Markdown body exceeds `50` non-empty lines.
5. **`fileOwnershipViolation` (`ERROR` / `WARNING`):**
   - `ERROR` if a `source_files` path is claimed by `> 1` `Module`, or a parent `Module` with `CONTAINS -> Module` children has non-empty `source_files`;
   - `WARNING` if a leaf `Module` exceeds `64` `source_files`.
6. **`untrackedProjectFile` (`WARNING` on `[INDEX]`):** Any file matching `workspace.code_extensions` inside `workspace.source_roots` or `workspace.test_roots` (excluding `workspace.ignored_dirs`) is absent from all `Module` `source_files` and `test_files`.
7. **`obsidianConfigDrift` (`WARNING` on `[INDEX]`):** `.obsidian/graph.json` diverges from `showArrow: true`, `showTags: false`, `showOrphans: false`, or the 6 folder `colorGroups`.
8. **`ghostSymbolDrift` (`WARNING`):** Backticked `PascalCase` identifiers (length `>= 4`, outside fenced code blocks) across context nodes and repository documentation MUST resolve to a declared code symbol, tracked file stem, build target, or standard platform/SDK/ontology allowlist term (checking the base type before `.` on compound dot-paths).
9. **`canonicalBodyStructure` (`ERROR`):** Every node body MUST include the §3.6 canonical headings and entry markers for its `entityType` (`System`/`Module`: `## 1. Architectural Role`, `## 2. Hard Invariants`, `## 3. State & Data Rules`; `Contract`: `## 1. Scope`, `## 2. Contract Guarantees`, `**C1`; `Workflow`: `## 1. Execution Pipeline`, `**Step 1`, `## 2. Behavioral`, `**G1`; `DecisionLog`: 100% parity between YAML `decisions[].id` and Markdown `## DEC-YYYY-MM-DD-NN` headings with `- **Why:**` and `- **Decision:**`).
10. **`semanticStaleness` (`INFO`, or `WARNING` with `--strict-staleness`):** Reports any `Module` whose `source_files` have `>= 5` version-control commits newer than the last commit touching its `.md` node, keeping default `--strict` validation deterministic while surfacing semantic drift on demand.
11. **`crossDocLinkIntegrity` (`ERROR`):** Repository engineering playbooks and specification documents MUST NOT reference non-existent automation scripts, specification files, context files, or backticked context node stems (`sys-*`, `mod-*`, `con-*`, `flow-*`, `dec-*`), ignoring template placeholders (e.g., `con-<name>.md`, `mod-*.md`).
12. **`orphanContractCoverage` (`WARNING`):** Every `Contract` node SHOULD have at least one incoming `USES` or `IMPLEMENTS` edge from a `Module` or `Workflow`.

---

## 6. Agent Mutation Checklist

Whenever code or architecture changes:
1. **Added / Moved / Deleted File:** Update `source_files` or `test_files` (and `updated_at`) in the owning leaf `mod-*.md`. Split any leaf module exceeding `64` source files into focused submodules under a parent `Module` hub.
2. **New Interface / Port / Schema:** Create `entities/contracts/con-<name>.md`, attach it via `CONTAINS: "[[con-<name>]]"` to its single owning `Module` (or `System`), and link consumers/implementers via `USES: "[[con-<name>]]"` / `IMPLEMENTS: "[[con-<name>]]"`.
3. **New Cross-Module Flow:** Create `entities/workflows/flow-<name>.md`, attach it via `CONTAINS` to its LCA (`mod-*`, `sys-*`, or `Composition` system), and list ordered `ROUTES_TO: "[[mod-...]]"` hops.
4. **Architectural Decision Change:** Record new ADR entry in the scoped `dec-*.md`. Never delete reversed decisions — mark them `status: "superseded"` with `superseded_by: "DEC-..."`.

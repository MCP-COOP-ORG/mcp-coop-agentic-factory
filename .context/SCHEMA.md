---
id: "schema:context-graph"
entityType: "GraphSpecification"
version: "1.0.0"
updated_at: "2026-10-29"
---

# Context Graph Specification & Agent Mutation Protocol (`SCHEMA.md`)

This document defines the strict schema and mutation rules for the `.context/` knowledge and code context graph. Every AI coding agent and developer MUST follow this specification so the graph remains 100% compatible with both local Git-based traversal and remote **Docker / GraphRAG / MCP (Neo4j, FalkorDB, Graphiti)** ingestion.

---

## 1. Directory Topology & Anti-Bloat Policy

```text
.context/
├── index.md                         # Root entry point & graph map (read FIRST on session start)
├── SCHEMA.md                        # This specification & mutation protocol
└── entities/
    ├── modules/                     # Architectural module nodes (mod-<layer>-<name>.md)
    ├── contracts/                   # Protocol & boundary contract nodes (con-<domain>-<name>.md)
    └── decisions/                   # Consolidated domain/date decision logs (dec-<YYYY-MM-DD>-<topic>.md)
```

### Anti-Bloat Rules (Zero File Explosion):
1. **No Micro-File Fragmentation:** Group cohesive files belonging to the same architectural module into a single `Module` node (`mod-*.md`).
2. **Consolidated Decision Logs:** Do **NOT** create hundreds of tiny numbered ADR files. Group architectural decisions by **Date + Architectural Scope** (`dec-YYYY-MM-DD-<scope>.md`), storing individual decision records as structured sub-entries (`decisions:` array in YAML frontmatter + Markdown sections).

---

## 2. Node YAML Frontmatter Schema (Property Graph Standard)

Every file inside `.context/entities/**/*.md` MUST start with a valid YAML frontmatter block containing these exact fields:

```yaml
---
id: "module:core.localization"           # Primary Key URI: <type>:<namespace>.<name>
entityType: "Module"                     # Allowed: Module | Contract | DecisionLog | DomainEntity
title: "Core Localization Module"        # Human/AI readable node name
layer: "Core"                            # Allowed: AppShell | Core | Domain | Features | Tests | CrossCutting
status: "active"                         # Bi-temporal status: active | deprecated | superseded
valid_from: "2026-10-29"                 # ISO-8601 date when this node/state became valid
updated_at: "2026-10-29"                 # ISO-8601 date of last modification
superseded_by: null                      # URI of replacing node if status == "superseded"
tags: ["macos", "swift", "swiftui"]      # Lowercase indexing tags for hybrid vector/graph filtering
source_files:                            # Workspace-relative paths anchored to this node
  - "agentic-factory/Core/Localization/Manager/LanguageManager.swift"
relations:                               # Directed typed edges to other graph nodes
  - type: "EXPOSES"
    target: "contract:localization.catalog"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---
```

---

## 3. Closed Ontology (Allowed Enumerations)

To guarantee deterministic Cypher / GQL / MCP queries when migrating to a graph database, agents MUST ONLY use the following identifiers:

### 3.1. `entityType` Values
| `entityType` | URI Prefix | File Prefix | Description |
| :--- | :--- | :--- | :--- |
| `Module` | `module:` | `mod-` | Cohesive group of source files forming an architectural module or test suite. |
| `Contract` | `contract:` | `con-` | Protocol, Environment key, FocusedValue, or cross-module schema boundary. |
| `DecisionLog` | `decision:` | `dec-` | Consolidated architectural decisions (ADRs) grouped by date and domain scope. |
| `DomainEntity` | `domain:` | `dom-` | Pure business domain models and use-case boundaries inside `Domain/`. |

### 3.2. `layer` Values
* `AppShell` — Application entry point, window lifecycle, root split layout, menu bridges.
* `Core` — Reusable infrastructure: Theme, Localization, Navigation, Accessibility, atomic UI components.
* `Domain` — Pure business entities, use cases, and repository protocols (zero UI framework coupling).
* `Features` — User-facing presentation modules (`Sidebar`, `Detail`, `Settings`, etc.).
* `Tests` — Unit (`Swift Testing`) and UI (`XCUITest`) verification suites.
* `CrossCutting` — Architecture-wide decisions and global contracts.

### 3.3. Directed Edge Types (`relations[].type`)
* `DEPENDS_ON` — Source node imports or invokes target node (`Module -> Module` or `Module -> Contract`).
* `EXPOSES` — Source module defines and publishes target contract (`Module -> Contract`).
* `IMPLEMENTS` — Source module provides concrete implementation of target contract (`Module -> Contract`).
* `GOVERNED_BY` — Source module or contract obeys architectural rules in target decision log (`Module/Contract -> DecisionLog`).
* `TESTED_BY` — Source module is verified by target test module (`Module -> Module`).
* `SUPERSEDES` — New decision or node replaces an older one (`DecisionLog -> DecisionLog`).

---

## 4. Bi-Temporal Mutation Protocol (How Agents Must Update the Graph)

Whenever an AI agent modifies project structure, adds/removes files, introduces a protocol, or makes an architectural trade-off:

1. **Adding/Removing/Moving a Swift File:**
   * Update the `source_files` array and `updated_at` field in the corresponding `.context/entities/modules/mod-*.md` node.
2. **Creating a New Module or Feature:**
   * Create `.context/entities/modules/mod-<layer>-<name>.md` using the schema in Section 2.
   * Register the node in `.context/index.md`.
3. **Creating or Changing a Cross-Module Protocol / Contract:**
   * Create or update `.context/entities/contracts/con-<domain>-<name>.md` and wire `EXPOSES` / `IMPLEMENTS` / `DEPENDS_ON` edges.
4. **Recording or Updating Architectural Decisions (Bi-Temporal Rule):**
   * Add new decisions to the current date/scope log `dec-YYYY-MM-DD-<scope>.md` (or append a new dated sub-entry to an existing domain decision log).
   * **Never silently delete a past architectural rule that was reversed.** Instead, mark the old decision entry as `status: "superseded"` with `superseded_by: "<new-decision-id>"` so agents always know *why* an older pattern was abandoned.

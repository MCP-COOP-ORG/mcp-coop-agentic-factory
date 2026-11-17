---
id: "dec:2026-11-17.modular-kit-architecture"
entityType: "DecisionLog"
title: "Modular Kit Architecture Decisions"
summary: "Repository-wide architectural decisions governing the 17-target hexagonal kit and Context Graph v3.0 ontology."
layer: "CrossCutting"
status: "active"
superseded_by: null
updated_at: "2026-11-17"
tags: ["hexagonal-ports", "context-graph-v3"]
decisions:
  - id: "DEC-2026-11-17-01"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-02"
    status: "active"
    superseded_by: null
relations: []
---
# Modular Kit Architecture Decisions

## `DEC-2026-11-17-01`: Multi-Target Hexagonal Package & Struct-Witness Ports
- **Context:** Monolithic app targets couple UI views directly to background runtime actors, slow incremental builds, and leak third-party SDKs.
- **Decision:** Isolate all production logic inside `AgenticFactoryKit` (`17` source targets + `10` test targets) under `package` visibility, decoupling `Feature*` and `PresentationState` from `Engine*` via `Sendable` struct-witness `*ActionPort` contracts wired solely in `mod-app-composition`.

## `DEC-2026-11-17-02`: Spanning-Tree Context Graph v3.0 & 3-Stage Progressive Retrieval
- **Context:** Flat context graphs with prose wikilinks tangle visual topology into a hairball and burn prompt tokens by dumping every leaf node at session start.
- **Decision:** Enforce `SCHEMA.md v3.0` across `.context/`: `CONTAINS` forms a strict `in-degree == 1` spanning tree, all YAML `relations[].target` use `"[[stem]]"` for full Obsidian visualization, prose wikilinks are banned, Turn-0 `<context_graph_index>` emits only `treeDepth <= 2` hubs, and `query_context` applies the Parent-Hub Traversal Guard by `relations[].type`.

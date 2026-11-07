---
id: "contract:runtime.system-harness"
entityType: "Contract"
title: "Declarative System Harness"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-07"
superseded_by: null
tags: ["system-harness", "bundled-dataset", "topology-graph", "prompt-compiler", "tool-filtering"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Declarative System Harness (`contract:runtime.system-harness`)

> Defines the modular `SystemHarness` bundle dataset, template renderer, declarative orchestrator and subagent topology graphs, and prompt compilation pipeline.

## 1. Scope & Architectural Invariants
- Isolates the built-in under-the-hood agent instruction dataset and interaction topology inside the root `SystemHarness` module (`Dataset`, `Tokens`, `DatasetLoader`, `Topology`) without cluttering the user-facing `Workspace -> Harness` UI.
- Eliminates hardcoded multiline system prompts, tool guidelines, and JSON schema descriptions from Swift source files by loading them from `SystemHarness/Dataset/` and rendering typed placeholders via `SystemHarnessTemplateRenderer`.
- Governs prompt node assembly, allowed coding tools (`AgentToolKind`), enabled harness commands (`AgentHarnessCommandKind`), and `[THK] -> [EXC]` cognitive routing through `SystemHarnessBlueprintProtocol`.

## 2. Acceptance Criteria
- **`AC-1` (Isolated Root `SystemHarness` Module):** Operates purely on `Foundation` (`Sendable`, `Codable`) alongside `Domain` and `Core`, remaining invisible in user-facing `Workspace -> Harness` columns.
- **`AC-2` (Zero Hardcoded Prompts in Swift):** Moves orchestrator/subagent prompts, tool-use guidelines, `<available_skills>` intro, ReAct iteration notices, and tool JSON schemas into `SystemHarness/Dataset/` markdown and JSON resources.
- **`AC-3` (Type-Safe Template Rendering):** Centralizes resource filenames and placeholders (`{{MAX_READ_LINES}}`, `{{DEFAULT_COMMAND_TIMEOUT_MS}}`, `{{MAX_REACT_ITERATIONS}}`) in `SystemHarnessTokens`, substituting values from `AgentToolTokens`.
- **`AC-4` (Declarative Topology Blueprint Protocol):** Specifies ordered `promptNodes: [SystemHarnessPromptNode]`, `allowedToolKinds`, `enabledCommandKinds`, and `routePolicy: SystemHarnessCognitiveRoutePolicy` on `SystemHarnessBlueprintProtocol`.
- **`AC-5` (Orchestrator & Subagent Topology Graphs):** Provides `DefaultOrchestratorHarnessGraph` (full tools and orchestration commands for `[MA]`) and `DefaultSubagentHarnessGraph` (execution-only tools/commands for `[SA]` without `spawn_subagent` or harness mutation).
- **`AC-6` (Automatic Bundle Sync for Default Manifests):** Tracks `isCustomSystemPrompt: Bool` on `AgentManifestDescriptor` so unmodified agents in `agents.json` automatically receive updated bundled prompts on rebuild.
- **`AC-7` (100% DRY Tool & Command Descriptions):** Derives `AgentHarnessCommandKind.defaultSummary` for coding tools directly from `AgentToolDefinition.description` loaded from `system-harness-catalog.json`.
- **`AC-8` (Pluggable Provider & Testability):** Supports custom dataset directories and blueprint injection via `DefaultSystemHarnessProvider` for deterministic unit testing.

## 3. Key Protocols & Domain Types
- **`SystemHarnessProviding` (`DefaultSystemHarnessProvider`)** — Root façade supplying the loaded `SystemHarnessDatasetSnapshot` and resolving blueprints for `[MA]` and `[SA]`.
- **`SystemHarnessBlueprintProtocol`** — Declarative graph contract defining prompt assembly nodes, allowed tools, enabled commands, and cognitive routing policy.
- **`SystemHarnessDatasetSnapshot` & `BundledSystemHarnessDatasetLoader`** — Immutable value snapshot and bundle loader parsing markdown prompt templates and `system-harness-catalog.json`.
- **`SystemHarnessPromptCompiler`** — Compiles ordered `SystemHarnessPromptNode` stages (base role, rules, `<context_graph_index>`, tool guidelines, `<available_skills>`) into `HarnessSystemPromptOutput`.
- **`SystemHarnessTemplateRenderer`** — Pure template engine replacing `{{TOKEN}}` placeholders with strongly typed runtime constants.

## 4. Participating Graph Nodes
- **Modules:** [[mod-system-harness]], [[mod-domain]], [[mod-core-runtime]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

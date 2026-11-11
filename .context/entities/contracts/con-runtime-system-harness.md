---
id: "contract:runtime.system-harness"
entityType: "Contract"
title: "Declarative System Harness"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-08"
superseded_by: null
tags: ["system-harness", "bundled-dataset", "topology-graph", "prompt-compiler", "tool-filtering"]
source_files:
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/SystemHarness/Tokens/SystemHarnessTokens.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessDatasetModels.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/BundledSystemHarnessDatasetLoader.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSystemHarnessProvider.swift"
  - "agentic-factory/Core/Runtime/Harness/Prompt/HarnessSystemPromptBuilder.swift"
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

> Defines the modular `SystemHarness` bundle dataset, template renderer, declarative orchestrator and subagent topology graphs, and mode-aware prompt compilation pipeline.

## 1. Scope & Architectural Invariants
- Isolates the built-in under-the-hood agent instruction dataset and interaction topology inside the root `SystemHarness` module (`Dataset`, `Tokens`, `DatasetLoader`, `Topology`) without cluttering the user-facing `Workspace -> Harness` UI.
- Eliminates hardcoded multiline system prompts, mode workflows, tool guidelines, and JSON schema descriptions from Swift source files by loading them from `SystemHarness/Dataset/` and rendering typed placeholders via `SystemHarnessTemplateRenderer`.
- Governs context-aware prompt node assembly across `(AgentEngineeringMode, AgentModelModuleKind)`, allowed coding tools (`AgentToolKind`), enabled harness commands (`AgentHarnessCommandKind`), and `[THK] -> [EXC]` cognitive routing through `SystemHarnessBlueprintProtocol`.

## 2. Acceptance Criteria
- **`AC-1` (Isolated Root `SystemHarness` Module):** Operates purely on `Foundation` (`Sendable`, `Codable`) alongside `Domain` and `Core`, remaining invisible in user-facing `Workspace -> Harness` columns.
- **`AC-2` (Zero Hardcoded Prompts in Swift):** Moves orchestrator/subagent prompts, `Loop` and `Graph` workflow instructions, tool-use guidelines, `<available_skills>` intro, ReAct iteration notices, and tool JSON schemas into `SystemHarness/Dataset/` markdown and JSON resources.
- **`AC-3` (Type-Safe Template Rendering):** Centralizes resource filenames and placeholders (`{{MAX_READ_LINES}}`, `{{DEFAULT_COMMAND_TIMEOUT_MS}}`, `{{MAX_REACT_ITERATIONS}}`) in `SystemHarnessTokens`, substituting values from `AgentToolTokens`.
- **`AC-4` (Declarative Topology Blueprint & Mode-Aware Prompt Compilation):** Compiles ordered `promptNodes: [SystemHarnessPromptNode]` according to `(engineeringMode: .loop | .graph, moduleKind: .thinking | .decision | .execution)` via `workflowInstructions(for:module:actorTag:)` and `toolUseGuidelines(for:module:)` so `Loop Engineering` and `[EXC]` receive only the 6 direct workspace tools without cognitive handoff leakage.
- **`AC-5` (Declarative Squad Topology Graphs):** Provides `DeclarativeAgentHarnessGraph` driven by `SystemHarnessAgentRoleSpec` (full tools and orchestration commands for `[MA]`, and role-scoped tools/commands for `[SA-1..N]` without `delegate_subagent` or harness mutation).
- **`AC-6` (Automatic Bundle Sync for Default Manifests):** Tracks `isCustomSystemPrompt: Bool` on `AgentManifestDescriptor` so unmodified agents in `agents.json` automatically receive updated bundled prompts on rebuild and persist them back to disk.
- **`AC-7` (100% DRY Tool & Command Descriptions):** Derives `AgentHarnessCommandKind.defaultSummary` for coding tools directly from `AgentToolDefinition.description` loaded from `system-harness-catalog.json`.
- **`AC-8` (Pluggable Provider & Testability):** Supports custom dataset directories and blueprint injection via `DefaultSystemHarnessProvider` for deterministic unit testing.

## 3. Key Protocols & Domain Types
- **`SystemHarnessProviding` (`DefaultSystemHarnessProvider`)** — Root façade supplying the loaded `SystemHarnessDatasetSnapshot`, mode-specific workflow/tool guidelines, and blueprints for `[MA]` and `[SA]`.
- **`SystemHarnessBlueprintProtocol`** — Declarative graph contract defining prompt assembly nodes, allowed tools, enabled commands, and cognitive routing policy.
- **`SystemHarnessDatasetSnapshot` & `BundledSystemHarnessDatasetLoader`** — Immutable value snapshot and bundle loader parsing markdown prompt templates and `system-harness-catalog.json`.
- **`SystemHarnessPromptCompiler` & `HarnessSystemPromptBuilder`** — Compiles ordered `SystemHarnessPromptNode` stages (base role + mode workflow, rules, `<available_skills>`, `<context_graph_index>`, mode-scoped `<tool_use_guidelines>`) into `HarnessSystemPromptOutput`.
- **`SystemHarnessTemplateRenderer`** — Pure template engine replacing `{{TOKEN}}` placeholders with strongly typed runtime constants.

## 4. Participating Graph Nodes
- **Modules:** [[mod-system-harness]], [[mod-domain]], [[mod-core-runtime]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

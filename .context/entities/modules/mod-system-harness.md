---
id: "module:system.harness"
entityType: "Module"
title: "Bundled System Harness Graph"
layer: "Core"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-11"
superseded_by: null
tags: ["system-harness", "bundled-dataset", "topology-graph", "prompt-compiler", "template-renderer"]
source_files:
  - "agentic-factory/SystemHarness/Tokens/SystemHarnessTokens.swift"
  - "agentic-factory/SystemHarness/Dataset/system-harness-catalog.json"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-plan.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-grill-me.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-goal.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-compact.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-learn.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-orchestrator-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-explorer-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-implementer-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-reviewer-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-loop-workflow.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-graph-workflow.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-subagent-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-decision-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-execution-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-tool-guidelines.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-graph-tool-guidelines.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-skills-intro.md"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessDatasetModels.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessTemplateRenderer.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/BundledSystemHarnessDatasetLoader.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultOrchestratorHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSubagentHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/DeclarativeAgentHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSystemHarnessProvider.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessDomainBridges.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:runtime.system-harness"
  - type: "IMPLEMENTS"
    target: "contract:runtime.cognitive-state-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Bundled System Harness Graph (`module:system.harness`)

> Encapsulates the bundled Markdown and JSON system harness dataset, template renderer, and declarative instruction topology graphs for `[MA]` and `[SA]` agents across `Loop Engineering` and `Graph Engineering` modes.

## 1. Architectural Responsibility
- Isolates all built-in system prompts, mode-specific workflows (`system-harness-loop-workflow.md`, `system-harness-graph-workflow.md`), tool usage guidelines (`system-harness-tool-guidelines.md`, `system-harness-graph-tool-guidelines.md`), and default agent blueprints inside `SystemHarness/` with zero hardcoded prose in `Core` or `Domain`.
- Compiles ordered instruction graphs (`DefaultOrchestratorHarnessGraph` and `DefaultSubagentHarnessGraph`) by merging bundled dataset templates with runtime context variables and active `(AgentEngineeringMode, AgentModelModuleKind)` routing state.
- Exposes read-only system blueprints and compiled prompts to `Core.Runtime` through `SystemHarnessProviding` (`DefaultSystemHarnessProvider`).

## 2. Key Subsystems & Types
- **`BundledSystemHarnessDatasetLoader` & `SystemHarnessDatasetModels`** — Loads and validates `system-harness-catalog.json` and companion `.md` prompt, workflow, and tool guideline templates from `Bundle.main`.
- **`SystemHarnessTemplateRenderer` & `SystemHarnessTokens`** — Performs deterministic `{{PLACEHOLDER}}` substitution using strongly typed token keys.
- **`DefaultOrchestratorHarnessGraph`, `DefaultSubagentHarnessGraph` & `DeclarativeAgentHarnessGraph`** — Declarative instruction and tool-access topology graphs for main orchestrator (`[MA]`) and resident subagent squad roles (`Explorer`, `Implementer`, `Reviewer`) backed by role prompt templates.
- **`SystemHarnessPromptCompiler` & `DefaultSystemHarnessProvider`** — Compiles role- and mode-specific system prompts (`workflowInstructions(for:module:actorTag:)`, `toolUseGuidelines(for:module:)`) and bridges catalog definitions into `Domain` manifest descriptors via `SystemHarnessDomainBridges`.

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-system-harness]], [[con-runtime-cognitive-state-graph]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-domain]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

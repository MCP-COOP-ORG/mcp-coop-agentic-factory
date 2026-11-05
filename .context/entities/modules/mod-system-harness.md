---
id: "module:system.harness"
entityType: "Module"
title: "Root SystemHarness Module (Bundled Markdown/JSON Dataset + Declarative Instruction & Interaction Graph)"
layer: "Core"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-05"
superseded_by: null
tags: ["macos", "swift", "system-harness", "dataset", "topology", "graph", "prompt", "tools"]
source_files:
  - "agentic-factory/SystemHarness/Tokens/SystemHarnessTokens.swift"
  - "agentic-factory/SystemHarness/Dataset/system-harness-catalog.json"
  - "agentic-factory/SystemHarness/Dataset/system-harness-orchestrator-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-subagent-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-tool-guidelines.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-skills-intro.md"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessDatasetModels.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessTemplateRenderer.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/BundledSystemHarnessDatasetLoader.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultOrchestratorHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSubagentHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSystemHarnessProvider.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessDomainBridges.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: `SystemHarness` (`module:system.harness`)

## Responsibility
Top-level module (`agentic-factory/SystemHarness/`) encapsulating the application's built-in under-the-hood agent harness without scattering hardcoded prompts or tool schemas across `Domain` or `Core`. Split into two cohesive layers:
1. **`Dataset/` & `DatasetLoader/`**: Versioned `.md` and `.json` assets packaged in `Bundle.main` (`system-harness-orchestrator-prompt.md`, `system-harness-subagent-prompt.md`, `system-harness-tool-guidelines.md`, `system-harness-skills-intro.md`, `system-harness-catalog.json`), parsed by `BundledSystemHarnessDatasetLoader` and rendered with type-safe placeholders via `SystemHarnessTemplateRenderer`.
2. **`Topology/`**: Declarative Instruction & Interaction Graphs (`DefaultOrchestratorHarnessGraph` for `[MA]` and `DefaultSubagentHarnessGraph` for `[SA]`), `SystemHarnessPromptCompiler`, `DefaultSystemHarnessProvider`, and `SystemHarnessDomainBridges`.

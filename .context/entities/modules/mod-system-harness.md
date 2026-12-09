---
id: "mod:system-harness"
entityType: "Module"
title: "System Harness"
summary: "Bundled read-only system harness dataset, 11-role inheritance graph, 7 deterministic workflows, and prompt/topology compiler."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-09"
unit: "SystemHarness"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["system-prompts", "topology-compiler", "bundled-dataset"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/DeclarativeAgentHarnessGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/DefaultSystemHarnessProvider.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessDomainBridges.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessPromptCompiler.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessRoleGraphResolver.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessWorkflowCatalog.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/SystemHarnessDatasetModels.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/SystemHarnessTemplateRenderer.swift"
  - "Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/SystemHarnessTokens.swift"
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[con-system-harness-and-subagent-squad]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
---
# System Harness

Bundled read-only system harness dataset, 11-role inheritance graph (`SystemHarnessRoleGraphResolver`), 7 deterministic workflows (`SystemHarnessWorkflowCatalog`), and prompt/topology compiler.

## 1. Architectural Role
- Packages default Markdown role prompts, 11 bundled role blueprints (`coordinator` + 7 base roles incl. `debugger` + 3 subclasses `docs`, `security`, `perf`), 7 `AgentWorkflowDefinition` pipelines (`wf.discovery`, `wf.plan`, `wf.implement`, `wf.debug`, `wf.review`, `wf.qa`, `wf.browser`), default `SystemHarnessSessionPreset`, tool schemas (`search_role_blueprints`, `delegate_subagent`, `advance_phase`, `complete_handoff`), and built-in slash commands inside `Bundle.module`.
- Compiles declarative Think / Decide / Execute harness graphs and role-scoped system prompts with byte-stable ordering for server KV-cache reuse, and serves in-memory role blueprint search without exposing internal role prompts.

## 2. Hard Invariants & Boundaries
- Zero hardcoded prompt prose in source files, zero `Bundle.main` lookups, zero external workspace scanning, zero legacy abbreviations or `Codable` fallbacks, and zero network or UI dependencies.

## 3. State & Data Rules
- Loads validated immutable `SystemHarnessDatasetSnapshot` values and renders pure prompt outputs and `RoleBlueprintSearchResult` passports.

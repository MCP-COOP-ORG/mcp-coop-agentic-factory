---
id: "mod:system-harness"
entityType: "Module"
title: "System Harness"
summary: "Bundled read-only system harness dataset, schema loader, and deterministic prompt/topology compiler for [MA] and resident subagents."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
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

Bundled read-only system harness dataset, schema loader, and deterministic prompt/topology compiler for [MA] and resident subagents.

## 1. Architectural Role
- Packages default Markdown instructions, AAIF squad manifests (Explorer, Implementer, Reviewer, Browser), and built-in slash command definitions inside Bundle.module.
- Compiles declarative [THK] <-> [DEC] -> [EXC] harness graphs and role-scoped system prompts with byte-stable ordering for server KV-cache reuse.

## 2. Hard Invariants & Boundaries
- Zero hardcoded prompt prose in source files, zero Bundle.main lookups, zero external workspace scanning, and zero network or UI dependencies.

## 3. State & Data Rules
- Loads validated immutable SystemHarnessDatasetSnapshot values and renders pure prompt outputs.

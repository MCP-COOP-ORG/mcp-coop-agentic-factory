---
id: "mod:system-harness"
entityType: "Module"
title: "System Harness"
summary: "Bundled read-only system harness dataset, 15 specialist role blueprints, session presets, and deterministic prompt/topology compiler."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-08"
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

Bundled read-only system harness dataset, 15 specialist role blueprints, session presets, and deterministic prompt/topology compiler.

## 1. Architectural Role
- Packages default Markdown role prompts, 15 bundled role blueprints across 4 departments (Coordination, Research & Discovery, Engineering, QA & Audit), default `SystemHarnessSessionPreset`, tool schemas (`search_role_blueprints`, `delegate_subagent`, `complete_handoff`), and built-in slash command definitions inside `Bundle.module`.
- Compiles declarative Think / Decide / Execute harness graphs and role-scoped system prompts with byte-stable ordering for server KV-cache reuse, and serves in-memory role blueprint search without exposing internal role prompts.

## 2. Hard Invariants & Boundaries
- Zero hardcoded prompt prose in source files, zero `Bundle.main` lookups, zero external workspace scanning, zero legacy abbreviations or `Codable` fallbacks, and zero network or UI dependencies.

## 3. State & Data Rules
- Loads validated immutable `SystemHarnessDatasetSnapshot` values and renders pure prompt outputs and `RoleBlueprintSearchResult` passports.

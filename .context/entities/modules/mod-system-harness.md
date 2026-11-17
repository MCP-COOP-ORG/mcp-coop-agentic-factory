---
id: "mod:system-harness"
entityType: "Module"
title: "System Harness"
summary: "System Harness module within build unit SystemHarness (8 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "SystemHarness"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["system-harness"]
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
relations: []
---
# System Harness

System Harness module within build unit SystemHarness (8 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

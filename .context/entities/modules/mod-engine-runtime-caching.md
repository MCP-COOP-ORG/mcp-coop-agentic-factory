---
id: "mod:engine-runtime.caching"
entityType: "Module"
title: "EngineRuntime — Caching"
summary: "EngineRuntime — Caching module within build unit EngineRuntime (3 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["caching"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/BranchPromptCacheCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/CacheAwareContextCompactor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/ToolOutputReadCacheStore.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentCachingAndCompactorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EngineRuntimeTestHelpers.swift"
relations: []
---
# EngineRuntime — Caching

EngineRuntime — Caching module within build unit EngineRuntime (3 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

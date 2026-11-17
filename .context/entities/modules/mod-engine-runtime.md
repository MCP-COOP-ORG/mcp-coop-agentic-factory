---
id: "mod:engine-runtime"
entityType: "Module"
title: "Engine Runtime Hub"
summary: "Target hub for EngineRuntime grouping 6 cohesive submodules."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["engine-runtime-hub"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-caching]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-execution]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-harness]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-llm]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-mcp]]"
---
# Engine Runtime Hub

Target hub for EngineRuntime grouping 6 cohesive submodules.

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

---
id: "mod:engine-runtime"
entityType: "Module"
title: "Engine Runtime Hub"
summary: "Core headless orchestration target grouping AgentKernel, cognitive/ReAct execution, 5-contour KV caching, harness discovery, LLM streaming, and MCP."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["runtime-hub", "agent-orchestration", "mcp-isolation"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-caching]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime-evaluation]]"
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

Core headless orchestration target grouping AgentKernel, cognitive/ReAct execution, 5-contour KV caching, harness discovery, LLM streaming, and MCP.

## 1. Architectural Role
- Coordinates the seven cohesive runtime subsystems (Kernel, Execution, Evaluation, Caching, Harness, LLM, MCP) behind Domain contracts.
- Serves as the sole build target in the workspace authorized to link the external MCP SDK.

## 2. Hard Invariants & Boundaries
- Compiles strictly nonisolated with zero UI, DesignSystem, or PresentationState imports.
- Encapsulates MCP SDK types via internal import so zero external protocol symbols leak into package APIs.

## 3. State & Data Rules
- Streams domain session events, telemetry reports, and diagnostic codes upward to AppComposition adapters.

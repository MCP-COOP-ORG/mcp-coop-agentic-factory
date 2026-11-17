---
id: "mod:engine-runtime.kernel"
entityType: "Module"
title: "EngineRuntime — Kernel"
summary: "EngineRuntime — Kernel module within build unit EngineRuntime (18 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["kernel"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+CheckoutAndUndo.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+EventAndTelemetryRecording.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+SubagentLifecycle.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService+Promotion.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSandboxPolicyService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSlashAndMentionService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/AgentTurnCancellationRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentMemoryFootprintFormatter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentRuntimeBridgeModels.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker+Reconstruction.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentKernelLifecycleAndUndoTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/KernelRuntimeTestSupport.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/RuntimeOrchestrationFacadesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionCatalogServiceTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SubagentOrchestrationRuntimeTests.swift"
relations:
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
---
# EngineRuntime — Kernel

EngineRuntime — Kernel module within build unit EngineRuntime (18 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

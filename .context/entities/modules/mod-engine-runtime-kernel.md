---
id: "mod:engine-runtime.kernel"
entityType: "Module"
title: "EngineRuntime — Kernel"
summary: "Reentrancy-safe AgentKernel actor, MutexBox SessionHandoffBlackboard, session catalog replay, agent tree orchestrator, and runtime service facades."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-08"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["agent-kernel", "session-lifecycle", "subagent-squad"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+CheckoutAndUndo.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+EventAndTelemetryRecording.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+SessionHelpers.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+SessionState.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+SubagentLifecycle.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnModels.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnRunnerBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService+Conveyor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService+Diagnostics.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService+Promotion.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Catalog/SessionCatalogService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/CheckoutUndoService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/AgentActivityLogger.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSandboxPolicyService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSlashAndMentionService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator+SquadAndResolution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/SessionHandoffBlackboard.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/SessionLifecycleCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/AgentTurnCancellationRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentMemoryFootprintFormatter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Handlers.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentRuntimeBridgeModels.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker+Reconstruction.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/TurnRunnerBridgeService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentActivityLoggerAndClearWatermarkTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentKernelLifecycleAndUndoTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentKernelMultiSessionIsolationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/GroupChatProjectionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HarnessControlDeckRuntimeTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/KernelRuntimeTestSupport.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/PipelineRuntimeCascadeStopTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/RuntimeOrchestrationFacadesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionCatalogServiceTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionHandoffBlackboardTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionLifecycleCoordinatorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SubagentOrchestrationRuntimeTests.swift"
relations:
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "IMPLEMENTS"
    target: "[[con-system-harness-and-subagent-squad]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# EngineRuntime — Kernel

Reentrancy-safe AgentKernel actor, session catalog replay, subagent squad lifecycle orchestrator, turn cancellation registry, and runtime service facades.

## 1. Architectural Role
- Manages concurrent per-session state machines (`sessions[UUID: SessionRuntimeState]`), Scratch-to-Project promotion, auto-isolated Git worktree / APFS CoW snapshots for concurrent same-project turns, and atomic Undo rollbacks.
- Owns `SessionHandoffBlackboard` (`MutexBox`-backed `nonisolated Sendable` `#H-N` registry with monotonic sequence allocation, zero-disk hot reads, cold JSONL replay, and Undo truncation), agent tree lifecycle orchestration, and deterministic `<subagent_memory_footprint>` synthesis.

## 2. Hard Invariants & Boundaries
- Strictly nonisolated actor and facade boundary; forbids main-actor isolation, `MainActor.run`, UI frameworks, localized `AppStrings` (emits `RuntimeDiagnosticCode` only), and implicit global active-session reads during persistence or hook recording.
- Every recording, hook, handoff, checkpoint, and cancellation call requires an explicit `sessionID`; `SessionHandoffBlackboard` never performs disk I/O inside `MutexBox` locks.
- Bounds idle loaded kernel sessions via LRU eviction (`maxIdleLoadedSessions`, also evicting `SessionHandoffBlackboard` RAM), stores only checkpoint digests/byteCounts in RAM, and bounds read/prompt caches via LRU and byte quotas.

## 3. State & Data Rules
- Shares a single injected `SessionCatalogService` for deterministic JSONL/handoff replay, isolates per-session manifests/snapshots/checkpoints in `AgentKernel.sessions`, truncates rolled-back `#H-N` handoffs via `CheckoutUndoService`, and executes cascade teardown (`SessionLifecycleCoordinator.deleteSessionCompletely`).

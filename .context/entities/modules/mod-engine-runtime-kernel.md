---
id: "mod:engine-runtime.kernel"
entityType: "Module"
title: "EngineRuntime — Kernel"
summary: "Reentrancy-safe AgentKernel actor, MutexBox SessionHandoffBlackboard, session catalog replay, agent tree orchestrator, and runtime service facades."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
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
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/AmbientRoutineScheduler.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService+Settings.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSandboxPolicyService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeSlashAndMentionService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator+SquadAndResolution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/SessionHandoffAttributionResolver.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/SessionHandoffBlackboard.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/SessionLifecycleCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/AgentTreeAllocationPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/AgentTurnCancellationRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/AuthorVerifierSubgraphRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/DisjointPathOwnershipGuard.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/HandoffPassByPointerService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/RuntimeTurnOrchestrator+SpeculativeRace.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SessionAgentTreeRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SpeculativeRaceOrchestrator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SquadOrchestrationTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SquadStallWatchdog.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SquadSubtreeLifecycleController.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentMemoryFootprintFormatter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+AuthorVerifier.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Handlers.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentOrchestrationService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentRuntimeBridgeModels.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentTurnEnvironmentBuilder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker+Reconstruction.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/TurnRunnerBridgeService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentActivityLoggerAndClearWatermarkTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentKernelLifecycleAndUndoTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentKernelMultiSessionIsolationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AmbientRoutineSchedulerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ContextSteeringEnforcementTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/GroupChatProjectionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HandoffAuthorVerifierAndWatchdogTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HarnessControlDeckRuntimeTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/KernelRuntimeTestSupport.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/PipelineRuntimeCascadeStopTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ProjectLessonMemoryAndSelectorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/RuntimeOrchestrationFacadesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionCatalogServiceTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionHandoffAttributionResolverTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionHandoffBlackboardTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SessionLifecycleCoordinatorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SpeculativeRaceOrchestratorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SquadTreeAndGuardsRuntimeTests.swift"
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
- Manages concurrent per-session state machines (`sessions[UUID: SessionRuntimeState]`), Scratch-to-Project promotion, auto-isolated Git worktree / APFS CoW snapshots, atomic Undo rollbacks, and KV-cache-safe tail injection (`<mission_steering_scope>` and `<project_learned_guardrails>` in `RuntimeTurnOrchestrator.effectiveContextSupplement`).
- Owns `SessionHandoffBlackboard` (`MutexBox`-backed `#H-N` registry), `SessionHandoffAttributionResolver` (pure path-to-`#H-N` diff attribution over `modifiedRelativePaths` and `exactAnchors`), recursive agent tree orchestration (`SessionAgentTreeRegistry`, `AgentTreeAllocationEvaluator`, `DisjointPathOwnershipGuard`, `HandoffPassByPointerService`, `SubagentTurnEnvironmentBuilder`, `AuthorVerifierSubgraphRunner`, `SquadSubtreeLifecycleController`, `SquadStallWatchdog`), `SpeculativeRaceOrchestrator` (parallel 2-candidate APFS CoW Arena races with zero-leak cleanup), deterministic `<subagent_memory_footprint>` synthesis, and `AmbientRoutineScheduler` (opt-in `0`-token `.context/` drift checks gated by `ContinuousClock` cooldown and active-turn pause).

## 2. Hard Invariants & Boundaries
- Strictly nonisolated actor and facade boundary; forbids main-actor isolation, `MainActor.run`, UI frameworks, localized `AppStrings` (emits `RuntimeDiagnosticCode` only), and implicit global active-session reads.
- Every recording, hook, handoff, checkpoint, path-claim, and cancellation call requires an explicit `sessionID`; `SessionHandoffBlackboard` and `SessionAgentTreeRegistry` never perform disk I/O inside `MutexBox` locks.
- Enforces project-configured `maxDelegationDepth` (default `1`), disjoint canonical `allowedRelativePaths` across parallel write-capable agents (or `.isolatedCoW`), bounded `<= 2`-round `AuthorVerifierSubgraphRunner` loops, `AmbientRoutineScheduler` `maxConcurrentRoutines = 1` with clean `shutdown()` teardown, and LRU eviction (`maxIdleLoadedSessions`) across kernel and blackboard RAM.

## 3. State & Data Rules
- Shares `SessionCatalogService` for deterministic JSONL/handoff replay, cascades `stopSubtree`/`sleepSubtree`/`dismissSubtree` down descendant agent trees while preserving `#H-N` envelopes, truncates rolled-back `#H-N` handoffs via `CheckoutUndoService`, and releases tree/path claims in `SessionLifecycleCoordinator.deleteSessionCompletely`.

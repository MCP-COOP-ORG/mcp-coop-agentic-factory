---
id: "mod:engine-runtime.execution"
entityType: "Module"
title: "EngineRuntime — Execution"
summary: "Cognitive graph and ReAct loop runners, permission safety gates, and native agent tool executors including query_context."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["tool-dispatch", "cognitive-loop", "progressive-context"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Permissions/CommandPermissionExecutionGate.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Permissions/StatelessCommandSafetyClassifier.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner+ToolExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner+StepExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner+ToolExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveBranchContextStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveDecisionNodeRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveExecutionNodeRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveLoopForemanEvaluator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+Streaming.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+SubagentFanOut.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/DecisionConsultationCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AdvancePhaseToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AgentToolArgumentDecoder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AgentToolCallSummarizer.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AgentToolDispatcher.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/CompleteHandoffToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/DelegateSubagentToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/EditFileToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/MCPToolCallExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/ReadFileToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/RunCommandToolExecutor+Dependencies.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/RunCommandToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/SearchCodebaseToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/SearchRoleBlueprintsToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/ToolExecutionHookPipeline.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/WriteFileToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Workflow/WorkflowInputValidator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Workflow/WorkflowOutputValidator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Workflow/WorkflowPhaseMachine.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Workflow/WorkflowPreActionRunner.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentCognitiveGraphAndForemanTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentReActLoopRunnerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentToolArgumentDecoderTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/CommandContextAndDispatcherToolsTests+WebViewAndDispatcher.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/CommandContextAndDispatcherToolsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/CommandPermissionSafetyGateTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/FileAndSearchToolExecutorsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HookPipelineTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ToolSecurityAndShadowMicroVMTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/WorkflowPhaseEngineRegressionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/WorkflowPhaseEngineTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ZeroTrustRuntimeIntegrationTests.swift"
relations:
  - type: "USES"
    target: "[[mod-engine-context]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
  - type: "USES"
    target: "[[con-context-graph-v3]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-hardened-browser-split-horizon]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "IMPLEMENTS"
    target: "[[con-system-harness-and-subagent-squad]]"
---
# EngineRuntime — Execution

Executes `Think⇄Decide→Execute` cognitive chains, ReAct tool loops, parallel `AgentInstanceID` fan-out lanes, permission/build safety gates, and native coding tools.

## 1. Architectural Role
- Dispatches validated tool calls (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`, `query_context`, `search_role_blueprints`, `delegate_subagent`, `advance_phase`, `complete_handoff`, browser actions, and MCP tools) via `AgentToolDispatcher`, `AgentToolCallSummarizer`, and `ToolExecutionHookPipeline`.
- Executes deterministic `AgentWorkflowDefinition` phase pipelines (`WorkflowInputValidator`, `WorkflowPreActionRunner`, `WorkflowPhaseMachine`, `WorkflowOutputValidator`) for specialist roles while keeping `Coordinator` unrestricted, runs concurrent `delegate_subagent` calls on parallel `withTaskGroup` lanes (`CognitiveNodeChainExecutor`), and serves `< 1 ms` in-memory `SearchRoleBlueprintsToolExecutor` / `QueryContextToolExecutor` lookups.

## 2. Hard Invariants & Boundaries
- Zero UI imports; all shell, filesystem, and network operations pass through `mod-engine-sandbox` authority, `CommandPermissionExecutionGate`, and `ParallelAuthorBuildGate` (blocking concurrent `swift build`/`swift test`/`xcodebuild` when `>= 2` write-capable authors are active).
- Recursive delegation is bounded by `maxDelegationDepth`; child `query_context` calls are confined to `scopedContextNodeIDs` expanded only via Parent-Hub-guarded edges, and session `ContextSteeringScope` boundaries (`.frozen` blocking read/write/`query_context`, `.readOnly` blocking write/edit, `.writable` pinning write scope) are enforced deterministically across `ReadFileToolExecutor`, `WriteFileToolExecutor`, `EditFileToolExecutor`, `QueryContextToolExecutor`, and inherited by subagents without widening while preserving the 5m KV-prefix cache via tail XML injection.

## 3. State & Data Rules
- Tool executors operate over immutable `AgentToolExecutionContext` snapshots; `CompleteHandoffToolExecutor` publishes validated `#H-N` `HandoffEnvelope` records to `SessionHandoffBlackboard` and emits thin `HandoffChipProjection` events.

---
id: "mod:engine-runtime.execution"
entityType: "Module"
title: "EngineRuntime — Execution"
summary: "Cognitive graph and ReAct loop runners, permission safety gates, and native agent tool executors including query_context."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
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
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AgentToolArgumentDecoder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/AgentToolDispatcher.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/DelegateSubagentToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/EditFileToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/MCPToolCallExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/ReadFileToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/RunCommandToolExecutor+Dependencies.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/RunCommandToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/SearchCodebaseToolExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/WriteFileToolExecutor.swift"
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

Executes `[THK]⇄[DEC]→[EXC]` cognitive chains, ReAct tool loops, subagent fan-out boundaries, command permission gates, and native coding tools.

## 1. Architectural Role
- Dispatches validated tool calls (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`, `query_context`, `delegate_subagent`, browser actions, and MCP tools).
- Serves progressive `query_context` slices directly from in-memory `ContextGraphSnapshot` via `con-context-graph-v3` without touching disk I/O.

## 2. Hard Invariants & Boundaries
- Zero UI imports; all shell, filesystem, and network operations pass through `mod-engine-sandbox` authority and permission gates.
- Recursive subagent delegation is blocked; subagent `query_context` calls are confined to `scopedContextNodeIDs` expanded only via Parent-Hub-guarded edges.

## 3. State & Data Rules
- Tool executors operate over immutable `AgentToolExecutionContext` snapshots and return deterministic `AgentToolResult` envelopes suitable for SHA-256 read-cache deduplication.

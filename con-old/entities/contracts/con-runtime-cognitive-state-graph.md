---
id: "contract:runtime.cognitive-state-graph"
entityType: "Contract"
title: "Cognitive State-Graph & Engineering Modes"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-08"
updated_at: "2026-11-12"
superseded_by: null
tags: ["cognitive-graph", "thk-dec-exc", "three-branch-memory", "engineering-mode", "live-tile-spinner"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/AgentCognitiveGraphRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveDecisionNodeRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveExecutionNodeRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveBranchContextStore.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+ExecutionEngine.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:workspace.agent-output-timeline"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Cognitive State-Graph Architecture & Engineering Modes (`contract:runtime.cognitive-state-graph`)

> Specifies the multi-node cognitive state-graph runtime (`[THK] ⇄ [DEC] → [EXC]`), three isolated per-agent persistent memory branches, live model tile spinners, and runtime switching between `Loop Engineering` and `Graph Engineering`.

## 1. Scope & Architectural Invariants
- Applies universally to every agent in a session (`[MA] Orchestrator`, `[SA-1]`, `[SA-2]`, `[SA-3]`), treating `[THK]`, `[DEC]`, and `[EXC]` as cognitive model organs (`AgentModelModuleKind`) attached to the agent's pipeline.
- Isolates three continuous conversation histories per agent (`[THK]`, `[DEC]`, `[EXC]`) in `Graph Engineering` persisted via `JSONLSessionEventStore` (`events-<agentCode>.jsonl`) so raw tool outputs and decision deliberations do not pollute `[THK]` while remaining intact across turns and synchronously truncatable on `Undo`.
- Supports two distinct engineering execution modes via `AgentEngineeringMode` (`.loop` vs `.graph`):
  1. **`Loop Engineering (`.loop`)`**: Classic single-context ReAct loop (`AgentReActLoopRunner`), routing Step 1 through `[THK]` and Steps `2..N` through `[EXC]` (with fallback to `[THK]`). All workspace coding tools are directly available on every step, and when `[DEC]` has active models for `[MA]`, optional `consult_decision` (`Short-Circuit` capable) and `Foreman` regression gating are enabled across the turn without mutating `toolsSignatureHash` (see [[con-runtime-decisions-api]]).
  2. **`Graph Engineering (`.graph`)`**: State-graph orchestration (`[THK] ⇄ [DEC] → [EXC]`, `AgentCognitiveGraphRunner`) with persistent memory branches for `.thinking` and `.execution`, stateless `Decisions API` arbitration in `.decision` ([[con-runtime-decisions-api]]), and cognitive handoff tools (`consult_decision`, `delegate_execution`).

## 2. Acceptance Criteria (`SDD AC-1 .. AC-10`)
- **`AC-1` (Universal Agent Graph Topology):** Runs the `[THK] ⇄ [DEC] → [EXC]` state graph identically for `[MA]` and any subagent `[SA-1..3]` using that agent's active model chains and bound harness.
- **`AC-2` (`[THK]` Entry/Exit Node & Hard Tool Gate):** `[THK]` owns user communication, context graph exploration (`query_context`, `read_file`, `search_codebase`), and small inline updates to existing files (`edit_file`). While `[EXC]` is active in `Graph Engineering`, direct `write_file` and `run_command` calls in `[THK]` are blocked (`AgentToolKind.isAllowedInThinkingWhenExecutionActive == false`) and MUST be delegated to `[EXC]` via `delegate_execution`, while architectural dilemmas are routed to `[DEC]` via `consult_decision`.
- **`AC-3` (`[DEC]` Decision Arbitrator & Human Escalation):** `[DEC]` evaluates `consult_decision(question, options, context_summary)` in an isolated tool-free branch against active project rules and returns either an internal `RESOLVED:` verdict to `[THK]` or an `ESCALATE_TO_USER:` directive that halts the graph turn so `[THK]` asks the user directly.
- **`AC-4` (`[EXC]` Autonomous Coding Sub-Loop & Blocker Return):** `[EXC]` executes `delegate_execution(task_specification, target_files, verification_command)` in an isolated coding loop (`maxExecutionNodeIterations = 10`) with direct access to the 6 workspace tools (`query_context`, `read_file`, `search_codebase`, `edit_file`, `write_file`, `run_command`) and zero cognitive handoff tools, returning either a concise completion report + modified file list or an `ARCHITECTURAL_BLOCKER:` escalation to `[THK]`.
- **`AC-5` (Three Persistent Context Branches per Agent Session):** Maintains separate `[LLMChatMessage]` histories for `.thinking`, `.decision`, and `.execution` per agent, recording `.cognitiveBranchTurnRecorded` events in `events-<agentCode>.jsonl` and replaying them via `SessionCatalogService.loadCognitiveBranchHistories`.
- **`AC-6` (Synchronous 3-Branch `Undo` Rollback):** Truncating `events-<agentCode>.jsonl` at a user prompt checkpoint (`truncateEventsFrom`) atomically rolls back `[THK]`, `[DEC]`, and `[EXC]` memory branches alongside workspace file changes.
- **`AC-7` (`Models (0)` Graceful Degradation & Chain Failover):** When `[DEC]` or `[EXC]` has zero active models (`Models (0)`), its handoff tool is omitted (or handled inline by `[THK]`); multi-model chains fail over automatically within the active node on transport/quota/auth errors.
- **`AC-8` (Live Rotating Model Tiles & Timeline Steps):** `WorkspaceViewModel.applyStreamingState` dynamically moves the spinning `.activityRing` across `[THK]`, `[DEC]`, and `[EXC]` tiles in `Workspace -> Pipeline -> Models`, while `AgentOutput` renders `ConversationProcessKind.cognitiveNode(.decision / .execution)` step rows.
- **`AC-9` (`Loop Engineering` vs `Graph Engineering` Switcher & Prompt Isolation):** `ModelsSettingsView` exposes an `Engineering Mode` card backed by `AppSegmentedTabPicker<AgentEngineeringMode>` and `AppProfileStore.engineeringMode` (default `.graph`), while `SystemHarnessPromptCompiler` dynamically compiles mode-specific workflow instructions and `<tool_use_guidelines>` for `(engineeringMode, moduleKind)`.
- **`AC-10` (Bundled `SystemHarness` Node & Workflow Prompts):** Stores all `[THK]`, `[DEC]`, and `[EXC]` node prompt templates, `Loop` vs `Graph` workflow templates, and cognitive handoff tool schemas inside `SystemHarness/Dataset/` with zero hardcoded prompt prose in `Core` or `Domain`.

## 3. Key Protocols & Domain Types
- **`AgentEngineeringMode` & `AgentModelModuleKind`** — Enums in `LLMModelDomainModels.swift` defining the active engineering mode (`.loop`, `.graph`) and cognitive pipeline modules (`.thinking` `[THK]`, `.decision` `[DEC]`, `.execution` `[EXC]`).
- **`AgentCognitiveToolKind`** — Handoff tool enum (`.consultDecision`, `.delegateExecution`) and typed argument/verdict payloads (`ConsultDecisionToolArguments`, `ConsultDecisionVerdict`, `DelegateExecutionToolArguments`, `DelegateExecutionReport`) in `AgentToolDomainModels.swift`.
- **`AgentCognitiveGraphRunner`, `CognitiveDecisionNodeRunner`, `CognitiveExecutionNodeRunner` & `CognitiveNodeChainExecutor`** — Modular `SRP` runtime components executing the `[THK] ⇄ [DEC] → [EXC]` state machine, `AgentReActLoopRunner` linear loop, and model chain failover.
- **`CognitiveBranchContextStore`** — Manages per-module `[LLMChatMessage]` conversation branches and bridges `.cognitiveBranchTurnRecorded` persistence with `SessionCatalogService`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-system-harness]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-feature-workspace]], [[mod-feature-agent-output]], [[mod-feature-detail-settings]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

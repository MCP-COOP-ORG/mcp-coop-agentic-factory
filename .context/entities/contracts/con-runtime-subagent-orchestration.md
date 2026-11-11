---
id: "contract:runtime.subagent-orchestration"
entityType: "Contract"
title: "Subagent Squad & Command Orchestration"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-11"
updated_at: "2026-11-11"
superseded_by: null
tags: ["subagent-orchestration", "agent-squad", "system-harness", "parallel-fanout", "memory-footprint", "scoped-context", "standby-lifecycle"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/SubagentOrchestrationModels.swift"
  - "agentic-factory/SystemHarness/Topology/DeclarativeAgentHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Dataset/system-harness-catalog.json"
  - "agentic-factory/Core/Runtime/Kernel/Subagents/SubagentOrchestrationService.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveNodeChainExecutor+SubagentFanOut.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/DelegateSubagentToolExecutor.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceSubagentControlCardView.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSubagentContextTileBuilder.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+Subagents.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.context-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-caching"
  - type: "DEPENDS_ON"
    target: "contract:runtime.token-telemetry"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Declarative Subagent Squad & Command Orchestration (`contract:runtime.subagent-orchestration`)

> Governs the declarative resident subagent squad (`Explorer`, `Implementer`, `Reviewer` by default) in `SystemHarness`, `[MA] -> [SA]` parallel command delegation (`delegate_subagent`), granular `Sleep / Working / Standby / Stopped` lifecycle, role-scoped `.context/` retrieval, shared-workspace Seatbelt enforcement, honest `Context` & `Telemetry` tabs, and deterministic `<subagent_memory_footprint>` KV-cache preservation.

## 1. Scope & Architectural Invariants
- Evolves [[con-runtime-agent-manifest]] and [[con-runtime-system-harness]] from single-orchestrator boot and mock subagent status badges into a **100% declarative resident agent squad** configured inside `SystemHarness/Dataset/system-harness-catalog.json` (`"agentSquad"`) and per-role Markdown prompt templates.
- Enforces **Zero Hardcoded Roles** in `Core` and `Features`: agent roster order, `AgentActorTag` mapping, `roleSlug`, `displayName`, UI `indentationLevel`, allowed `AgentToolKind` list, `SubagentMCPAccessPolicy`, `filesystemWriteAllowed`, `includesContextGraphIndex`, `maxContextGraphDepth`, and `maxReActIterations` are read exclusively through `SystemHarnessProviding`.
- Preserves Clean Architecture boundaries: `Domain` defines pure `Sendable` / `Codable` orchestration contracts; `SystemHarness` loads declarative squad specs and compiles role blueprints; `Core/Sandbox` + `Core/Runtime` execute concurrent subagent loops, Seatbelt isolation, cancellation, and caching; `Features/Workspace` + `Features/PromptComposer` render indented tiles, lifecycle badges, read-only subagent control cards, and scoped `Context` projections.

---

## 2. Acceptance Criteria (`AC-1 .. AC-11`)

- **`AC-1` (100% Declarative `SystemHarness` Squad — Zero Hardcode):**
  All squad members (`[MA] Orchestrator` at `indentationLevel: 0` and default subagents `[SA-1] Explorer`, `[SA-2] Implementer`, `[SA-3] Reviewer` at `indentationLevel: 1`), their system prompt templates, allowed tools, MCP inheritance policy, filesystem write policy, context graph depth, and `delegate_subagent` JSON Schema live declaratively in `SystemHarness/Dataset/`. Modifying or extending the swarm requires zero Swift `switch` edits on role names.
- **`AC-2` (Persistent Indented Roster in `Agents` Column):**
  Every new and restored chat displays `[MA] Orchestrator` locked at the top (`.pinnedLocked`, `indentationLevel = 0`) and all declared subagents indented underneath (`indentationLevel = 1`), starting in cold `.sleeping` state (`0 tok`, `Context (0)`, `Telemetry (0)`). Resident subagents are never killed or removed from the roster.
- **`AC-3` (Lifecycle State Machine & Granular `Stop / Sleep`):**
  Each subagent follows `sleeping -> working -> standby | stopped -> sleeping`:
  - `sleeping`: cold start of chat or after memory reset (`moon.zzz` muted accessory);
  - `working`: active execution (`activityRing` spinner on the subagent tile; `[MA]`'s `activityRing` displays live `activeCount` of currently `.working` subagents when `> 0`, and `nil` when `0`);
  - `standby`: completed at least one turn in the chat and holds warm isolated memory + hot server KV prefix;
  - `stopped`: interrupted mid-turn (`stop.circle` accessory).
  Clicking `Stop` on a `.working` subagent cancels **only** that subagent's `Task` and returns `[Subagent stopped by user]` to `[MA]` without failing `[MA]`'s turn. Clicking `Stop` on `[MA]` cascades cancellation to `[MA]` and all `.working` subagents. Clicking `Sleep (Reset Memory)` on a `.standby` or `.stopped` subagent transitions it back to `.sleeping` and clears its active memory window and cache branch.
- **`AC-4` (Command Orchestration via `delegate_subagent` & Parallel Fan-Out):**
  `[MA]` wakes subagents via `delegate_subagent(agent, objective, target_context_nodes, allowed_paths, reset_context)`. When `[MA]` emits multiple `delegate_subagent` tool calls targeting distinct subagents in a single step (in either `Loop` or `Graph` mode), the runtime executes them concurrently via structured `withTaskGroup`, returning deterministic ordered `AgentToolResult` reports (or `ARCHITECTURAL_BLOCKER:` escalations) without leaking raw subagent tool transcripts into `[MA]`'s prompt window.
- **`AC-5` (Read-Only Subagent Inspection & Control Card):**
  Selecting a subagent tile in `Workspace -> Agents` displays its isolated `AgentOutput` timeline, `Pipeline`, `Harness`, `Context`, and `Telemetry`, while replacing the bottom `PromptComposerView` with `WorkspaceSubagentControlCardView` (built atop `AppActionBannerCardView`) offering contextual actions: `Stop` (when `.working`), `Sleep (Reset Memory)` (when `.standby` or `.stopped`), and `Switch to [MA]`. Direct user prompt submission remains exclusive to `[MA]`.
- **`AC-6` (Warm Isolated Subagent Memory & `reset_context`):**
  Each subagent stores events in its own `events-SA-N.jsonl` with zero access to `[MA]`'s chat history. Subsequent wakeups with `reset_context: false` append to the subagent's existing session window (`standby -> working`), preserving its warm server KV-cache prefix. Passing `reset_context: true` (or manual `Sleep`) records a reset marker so subsequent wakeups start from a clean history window and fresh cache branch.
- **`AC-7` (Self-Sufficient `Loop` Pipeline per Subagent):**
  Regardless of `[MA]`'s engineering mode (`Loop` or 3-node `Graph`), subagents always execute in a fast autonomous `Loop` (`AgentReActLoopRunner`) using a single per-role model chain (`Primary + Fallback`, stored under the `.execution` module slot for that `actorTag` in `LLMModelCatalogConfiguration` / `SessionWorkspaceSnapshot`) rendered as a single `Loop` model card in `Pipeline -> Models`. Subagents never prompt the user directly (`/grill-me` is orchestration-only).
- **`AC-8` (Role Least-Privilege, Shared Workspace & Parent Turn `Undo`):**
  All agents in a session share the session's `WorkspaceAuthority` root (`Project` or `Worktree`) so compiler caches and `Inspector -> Changes` stay unified, and file mutations performed by `Implementer` attach to the active parent `[MA]` user turn checkpoint so clicking `Undo` on the user's message reverts subagent edits too. Role capabilities:
  - `Explorer` (`SA-1`): `read_file`, `search_codebase`, `query_context`, `mcpAccessPolicy: .readOnly`, `filesystemWriteAllowed: false`;
  - `Implementer` (`SA-2`): `read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`, `query_context`, `mcpAccessPolicy: .inherited`, `filesystemWriteAllowed: true`;
  - `Reviewer` (`SA-3`): `read_file`, `search_codebase`, `query_context`, `run_command`, `mcpAccessPolicy: .readOnly`, `filesystemWriteAllowed: false` (Seatbelt allows `/tmp` `sessionTempDirectoryURL` writes for tools/compilers while keeping `rootDirectoryPath` strictly read-only at the XNU kernel boundary).
- **`AC-9` (Role-Filtered `Harness` Inheritance & Persistent Overrides):**
  Subagents inherit `[MA]`'s active `Rules`, `Skills`, `Hooks`, and `MCP` filtered by `roleSpec.mcpAccessPolicy` (`.none` hides MCP; `.readOnly` exposes only read-only MCP tools/resources; `.inherited` exposes all active MCP tools). Toggling a harness tile inside a subagent's `Harness` tab persists per-role overrides in `disabledHarnessIDsByAgent` (`manifest.json` + `agents.json`).
- **`AC-10` (Scoped `query_context` & Honest `Context` / `Telemetry` Tabs):**
  Subagent blueprints omit `.projectContextGraphIndex` (`includesContextGraphIndex == false`) so full `<context_graph_index>` XML is never injected into subagent system prompts. `QueryContextToolExecutor` enforces `context.scopedContextNodeIDs`: root graph dumps (`node_id == nil`) return the scoped node list instead of the entire repository graph, and node queries are restricted to `target_context_nodes` and their neighbors within `maxContextGraphDepth`. In UI, `.sleeping` subagents render `Context (0)` and `Telemetry (0)`; once woken, `Context` renders `[BRIEF]` (level `0`) + recommended/queried `.context/` nodes and read/modified `[FILE]` tiles (level `1`) with token badges.
- **`AC-11` (5-Contour Caching & Deterministic `<subagent_memory_footprint>`):**
  No forced `/compact` runs at the end of a subagent turn (preserving the 5-minute hot server KV prefix). All 5 contours (`BranchPromptCacheCoordinator`, `ToolOutputReadCacheStore` with cross-agent `invalidateFile(sessionID:relativePath:)`, progressive disclosure, and observation masking) operate per `(sessionID, actorTag)`. At the end of every completed subagent turn, the runtime deterministically appends a ~30-token `<subagent_memory_footprint>` block to `AgentToolResult.content` so `[MA]` sees what warm context the subagent already holds in `Standby`.

---

## 3. Canonical Cross-Layer Contracts & Schemas

### 3.1. `system-harness-catalog.json` Extensions
1. **`"agentSquad"` array** (`[SystemHarnessSquadMemberDTO]`):
   Declares `[MA]` (`actorCode: "MA"`, `roleSlug: "orchestrator"`, `displayName: "Orchestrator"`, `indentationLevel: 0`, `includesContextGraphIndex: true`, `filesystemWriteAllowed: true`, `mcpAccessPolicy: "inherited"`) and default subagents:
   - `SA-1` (`roleSlug: "explorer"`, `displayName: "Explorer"`, `indentationLevel: 1`, `promptTemplateName: "system-harness-explorer-prompt"`, `allowedTools: ["read_file", "search_codebase", "query_context"]`, `mcpAccessPolicy: "read_only"`, `filesystemWriteAllowed: false`, `includesContextGraphIndex: false`, `maxContextGraphDepth: 1`, `maxReActIterations: 10`)
   - `SA-2` (`roleSlug: "implementer"`, `displayName: "Implementer"`, `indentationLevel: 1`, `promptTemplateName: "system-harness-implementer-prompt"`, `allowedTools: ["read_file", "write_file", "edit_file", "search_codebase", "run_command", "query_context"]`, `mcpAccessPolicy: "inherited"`, `filesystemWriteAllowed: true`, `includesContextGraphIndex: false`, `maxContextGraphDepth: 2`, `maxReActIterations: 15`)
   - `SA-3` (`roleSlug: "reviewer"`, `displayName: "Reviewer"`, `indentationLevel: 1`, `promptTemplateName: "system-harness-reviewer-prompt"`, `allowedTools: ["read_file", "search_codebase", "run_command", "query_context"]`, `mcpAccessPolicy: "read_only"`, `filesystemWriteAllowed: false`, `includesContextGraphIndex: false`, `maxContextGraphDepth: 1`, `maxReActIterations: 10`)
2. **`"delegate_subagent"` tool schema** in `"tools"`:
   - `agent` (`string`, required): Target subagent `roleSlug` (e.g., `"explorer"`, `"implementer"`, `"reviewer"`) or code (`"SA-1"`, `"SA-2"`, `"SA-3"`).
   - `objective` (`string`, required): Self-contained task brief and expected output format.
   - `target_context_nodes` (`string`, optional): Comma-separated `.context/` node IDs or file stems recommended for `query_context`.
   - `allowed_paths` (`string`, optional): Comma-separated relative directory/file paths scoping the task.
   - `reset_context` (`boolean`, optional): When `true`, clears the subagent's prior chat memory and KV branch before starting; defaults to `false` (warm continuation).

### 3.2. Deterministic `<subagent_memory_footprint>` Format (`AC-11`)
```xml
<subagent_memory_footprint>
agent: [SA-1] Explorer | state: standby | window_tokens: ~2450 | kv_cache: warm
context_nodes: mod-core-runtime, con-runtime-subagent-orchestration
files_in_memory: agentic-factory/Core/Runtime/Kernel/AgentKernel.swift (read), ...
</subagent_memory_footprint>
```

### 3.3. Core Domain Types (`Domain`)
- `SubagentLifecycleState` (`.sleeping`, `.working`, `.standby`, `.stopped`) + `InfoTileTopAccessory.subagentLifecycle(SubagentLifecycleState)`
- `SubagentMCPAccessPolicy` (`.none = "none"`, `.readOnly = "read_only"`, `.inherited = "inherited"`)
- `SystemHarnessAgentRoleSpec`, `SubagentDelegationRequest`, `SubagentTouchedFileEntry`, `SubagentWorkingContextSnapshot`
- `AgentToolKind.delegateSubagent = "delegate_subagent"` & `AgentHarnessCommandKind.delegateSubagent = "delegate_subagent"`
- `AgentSessionEventPayload.subagentStateChanged(state: SubagentLifecycleState, resetMemory: Bool)`
- `SubagentContextSlice` extended with `targetContextNodeIDs: [String]` and `resetContext: Bool`
- `AgentToolExecutionContext` extended with `scopedContextNodeIDs: Set<String>?` and `maxScopedContextDepth: Int?`
- `SystemHarnessProviding` extended with:
  - `var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] { get }`
  - `var declaredSquadAgents: [AgentActorTag] { get }`
  - `func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec`
  - `func resolveSubagent(by identifier: String) -> SystemHarnessAgentRoleSpec?`

### 3.4. Coordinator <-> ViewModel Seam (`Core/Runtime` <-> `Features/Workspace`)
- **`WorkspaceRuntimeCoordinator` (`WorkspaceRuntimeCoordinator+Subagents.swift`):**
  - `public var onSubagentStatesDidChange: (([AgentActorTag: SubagentLifecycleState]) -> Void)?`
  - `public var onSubagentWorkingContextsDidChange: (([AgentActorTag: SubagentWorkingContextSnapshot]) -> Void)?`
  - `public func stopAgent(_ actorTag: AgentActorTag)`
  - `public func putSubagentToSleep(_ actorTag: AgentActorTag) async`
- **`WorkspaceViewModel` (`WorkspaceViewModel+Subagents.swift`):**
  - `public var onStopAgentRequested: ((AgentActorTag) -> Void)?`
  - `public var onPutSubagentToSleepRequested: ((AgentActorTag) -> Void)?`
  - `public func applySubagentLifecycleStates(_ states: [AgentActorTag: SubagentLifecycleState])`
  - `public func applySubagentWorkingContexts(_ snapshots: [AgentActorTag: SubagentWorkingContextSnapshot])`
  - `public func requestStopAgent(_ actorTag: AgentActorTag)`
  - `public func requestPutSubagentToSleep(_ actorTag: AgentActorTag)`
  - `public func switchSelectionToMainAgent()`

---

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-system-harness]], [[mod-core-sandbox]], [[mod-core-components]], [[mod-core-localization]], [[mod-core-runtime]], [[mod-feature-prompt-composer]], [[mod-feature-workspace]], [[mod-app-shell]], [[mod-tests-suite]]
- **Contracts:** [[con-runtime-system-harness]], [[con-runtime-agent-manifest]], [[con-runtime-coding-tools-react]], [[con-runtime-context-graph]], [[con-runtime-agent-caching]], [[con-runtime-token-telemetry]], [[con-runtime-sandbox]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

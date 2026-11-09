---
id: "contract:runtime.token-telemetry"
entityType: "Contract"
title: "Agent Token Telemetry & Context Audit"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-09"
updated_at: "2026-11-09"
superseded_by: null
tags: ["token-telemetry", "otel-genai", "prompt-caching", "context-token-audit", "jsonl-ledger"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/Telemetry/AgentTelemetryDomainModels.swift"
  - "agentic-factory/Domain/Contracts/SessionTelemetryContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/ContextGraphDomainModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/OpenAIToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/AnthropicToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphTokenEstimator.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/WorkspaceContextGraphScanner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveNodeChainExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+ExecutionEngine.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLTelemetryStore.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopColumn.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceContextTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTelemetryTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceAgentSession.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.cognitive-state-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.context-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "contract:workspace.agent-output-timeline"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Agent Token Telemetry & Context Weight Audit (`contract:runtime.token-telemetry`)

> Spec-Driven Development (SDD) specification defining end-to-end LLM token telemetry extraction, `.context/` progressive disclosure token weight auditing, the 4th `Workspace -> Telemetry` 3-level tile hierarchy (`[SUM]` $\rightarrow$ `[TURN]` $\rightarrow$ `[THK]/[DEC]/[EXC]`), and dual-write OpenTelemetry GenAI `JSONL` analytical storage in `~/.mcp-coop/`.

---

## 1. Business Acceptance Criteria (`SDD AC-1 .. AC-6`)

### `AC-1` — Progressive Disclosure Token Weight Badge (`Tokens`) in `Workspace -> Context`
- Every `.md` node tile rendered in `Workspace -> Context` (`[INDEX]`, `[MOD]`, `[CON]`, `[DEC]`) displays a `Tokens` tag chip (`InfoTileTagCategory.tokens`) showing the formatted token weight of the `.md` file itself (e.g., `420` or `1.2K`) using deterministic `UTF-8 byteLength / 4` estimation (`HarnessRuleParser.charsPerTokenEstimate`).
- Hovering over the `Tokens` chip or the tile's `i` (`infoTooltip`) surfaces a progressive-disclosure comparison:
  - **On `[MOD]`, `[CON]`, `[DEC]` tiles:**
    1. `Direct .md (read_file): <markdownTokens> tok` — cost if the agent reads the raw `.md` file directly.
    2. `Graph Slice (query_context): <querySliceTokens> tok` — cost when fetched via `query_context(node_id, depth: 1, include_ast: true)` (includes `.md` body + 1-hop neighbor summaries + extracted Swift AST symbol signatures).
  - **On the root `[INDEX]` tile:**
    1. `System Prompt Header (<context_graph_index>): <systemPromptIndexTokens> tok` — lightweight XML map injected on every turn.
    2. `Direct index.md (read_file): <indexMarkdownTokens> tok` — raw `index.md` file weight.
    3. `Full Graph (.md sum): <totalMarkdownTokens> tok` — total weight of all `.md` files in `.context/` if loaded eagerly without progressive disclosure.

### `AC-2` — 4th Top Tab `Telemetry` in `Workspace`
- `WorkspaceTopTab` includes a 4th tab `.telemetry` (`Pipeline | Harness | Context | Telemetry`, accessibility ID `workspace.tab.telemetry`).
- Selecting `Telemetry` renders a single full-width column (`WorkspaceTopColumnKind.telemetry`) scoped to the currently selected agent tile (`[MA]` Orchestrator or `[SA-1..3]` Subagents).

### `AC-3` — 3-Level Hierarchical Tile Tree in `Workspace -> Telemetry`
- `WorkspaceTelemetryTileTreeBuilder` builds a single-column `InfoTileEntity` tree with 3 levels:
  1. **Level `0` (`indentationLevel: 0`, `.pinnedLocked`, badge `[SUM]`, ID `<agentCode>_telemetry_summary`):** Cumulative **Session Summary** for the selected agent across all turns in the active conversation. Always visible (even in a brand-new conversation with `0` counters before the first prompt).
  2. **Level `1` (`indentationLevel: 1`, badge `[TURN]`, ID `telemetry_turn_<turnID>`):** One tile per user prompt $\rightarrow$ agent completion flow (newest turns or chronological turns with live `.activityRing` spinner while `isRunning == true`).
  3. **Level `2` (`indentationLevel: 2`, badge `[THK]` / `[DEC]` / `[EXC]`, ID `telemetry_step_<stepID>`):** Individual LLM invocation step tiles inside that turn (`stepIndex`, cognitive module badge, model display name).

### `AC-4` — 4 Harmonized Chips on `Telemetry` Tiles & Analytical `i` Passport
- Every tile in `Workspace -> Telemetry` (`[SUM]`, `[TURN]`, `[THK]/[DEC]/[EXC]`) renders **4 harmonized tag chips** with distinct `InfoTileTagCategory` values:
  1. **`.inputTokens` (`In`):** Formatted total `inputTokens` (e.g., `14.2K`).
  2. **`.cachedTokens` (`Cached`):** Formatted `cacheReadInputTokens` + hit rate percentage (e.g., `10.8K (76%)`).
  3. **`.outputTokens` (`Out`):** Formatted `outputTokens` (e.g., `640`).
  4. **Context chip:**
     - On `[SUM]` and `[TURN]`: category `.duration` (`Turns (N) · Xs` on `[SUM]`, `Steps (N) · Xs` on `[TURN]`).
     - On `[THK]` / `[DEC]` / `[EXC]` step tiles: category `.models` (`<modelDisplayName> · Tools (<toolCallsEmittedCount>/<declaredToolCount>)`).
- Detailed engineering telemetry (`Uncached Input`, `Cache Read`, `Cache Write / Creation`, `Reasoning Tokens`, `Total Tokens`, `Cache Hit %`, `TTFT ms`, `Duration ms`, `Generation Speed tok/s`, `Engineering Mode: Loop/Graph`, `System Prompt Tokens`, `Declared Tools`, `Emitted Tool Calls`, `Finish Status`) is exposed in chip `detailItems` and the tile's `infoTooltip` (`i` popover).

### `AC-5` — SSE Token Usage Normalization & Dual-Write Flat `JSONL` in `~/.mcp-coop/`
- **OpenAI-Compatible SSE (`OpenAIToolWireCodec`):**
  - Outbound streaming payloads include `"stream_options": ["include_usage": true]`.
  - `StreamAccumulator.consume(json:)` inspects `json["usage"]` **before** early-returning on empty `choices` (`choices: []` is standard on the final OpenAI usage chunk).
  - Extracts `prompt_tokens`, `completion_tokens`, `prompt_tokens_details.cached_tokens` (or DeepSeek `prompt_cache_hit_tokens`), `prompt_tokens_details.cache_creation_input_tokens` (if present), and `completion_tokens_details.reasoning_tokens`, emitting `.usage(LLMTokenUsage)`.
- **Anthropic Messages SSE (`AnthropicToolWireCodec`):**
  - Captures `input_tokens`, `cache_read_input_tokens`, and `cache_creation_input_tokens` from `message_start.message.usage`, and updates `output_tokens` in `message_delta.usage`.
  - Normalizes total `inputTokens = uncachedInput + cacheReadInputTokens + cacheCreationInputTokens` per OpenTelemetry GenAI conventions so `cacheHitRate = cacheReadInputTokens / inputTokens` is uniform across providers.
  - Emits `.usage(LLMTokenUsage)` on `message_stop`.
- **Fallback Estimation in `CognitiveNodeChainExecutor`:**
  - If a custom/local endpoint completes a stream without emitting `.usage`, `CognitiveNodeChainExecutor` computes a deterministic fallback `LLMTokenUsage` from request message bytes and streamed response bytes (`UTF-8 byteLength / 4`).
- **Dual-Write Flat Analytical `JSONL` (`JSONLTelemetryStore`):**
  - Every completed LLM step appends a single-line JSON object (`snake_case` keys aligned with OpenTelemetry `gen_ai.*` semantic conventions) with `0o700` directory / `0o600` file permissions to:
    1. `~/.mcp-coop/sessions/<SessionUUID>/telemetry-<agentCode>.jsonl` — per-session per-agent file for instant UI restoration and `Undo` truncation.
    2. `~/.mcp-coop/telemetry/token-ledger.jsonl` — global cross-session/cross-project analytical ledger for `DuckDB`, `Polars`, or `Pandas`.

### `AC-6` — Live Streaming Reactivity, Session Restore & `Undo` Rollback
- When a user turn starts, `WorkspaceRuntimeCoordinator` creates a running `AgentTelemetryTurnSummary` (`isRunning: true`) and updates `WorkspaceViewModel` so `[TURN]` appears immediately with a spinning `.activityRing`.
- As each `[THK]`, `[DEC]`, or `[EXC]` step finishes inside `CognitiveNodeChainExecutor`, `AgentKernel.recordTelemetryStep` persists the `AgentTelemetryStepRecord` to `JSONLTelemetryStore` and refreshes `WorkspaceViewModel` live.
- Switching conversations or restarting the app loads `telemetry-<agentCode>.jsonl` via `AgentKernel.loadTelemetrySteps` and reconstructs `AgentSessionTelemetrySnapshot`.
- Rolling back a turn via `Undo` calls `AgentKernel.truncateTelemetrySteps`, removing records for undone `turnID`s from both `telemetry-<agentCode>.jsonl` and `token-ledger.jsonl` and refreshing the `Telemetry` tab.

---

## 2. Canonical Domain Types & Contracts

### 2.1. `LLMTokenUsage` & `LLMStreamEvent` (`LLMModelDomainModels.swift`)
```swift
public struct LLMTokenUsage: Codable, Hashable, Sendable {
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheReadInputTokens: Int
    public let cacheCreationInputTokens: Int
    public let reasoningOutputTokens: Int

    public var uncachedInputTokens: Int {
        max(0, inputTokens - cacheReadInputTokens - cacheCreationInputTokens)
    }

    public var totalTokens: Int {
        inputTokens + outputTokens
    }

    public var cacheHitRate: Double {
        guard inputTokens > 0 else { return 0 }
        return Double(cacheReadInputTokens) / Double(inputTokens)
    }

    public static let zero = LLMTokenUsage(
        inputTokens: 0,
        outputTokens: 0,
        cacheReadInputTokens: 0,
        cacheCreationInputTokens: 0,
        reasoningOutputTokens: 0
    )

    public static func + (lhs: LLMTokenUsage, rhs: LLMTokenUsage) -> LLMTokenUsage
}
```
- `LLMStreamEvent` adds `case usage(LLMTokenUsage)` alongside `.textDelta(String)` and `.toolCall(LLMToolCall)`.

### 2.2. `AgentTelemetryDomainModels.swift` (`Domain/Models/Runtime/Telemetry/`)
- **`AgentTelemetryStepFinishStatus`**: `String, Codable, Hashable, Sendable` — `.completed = "completed"`, `.toolCalls = "tool_calls"`, `.failed = "failed"`, `.cancelled = "cancelled"`.
- **`AgentTelemetryStepRecord`**: `Identifiable, Codable, Hashable, Sendable` (encoded with explicit `CodingKeys` in `snake_case` for OTel GenAI JSONL compatibility: `schema_version`, `id`, `timestamp`, `project_id`, `project_name`, `session_id`, `turn_id`, `turn_index`, `Prompt_preview` -> `prompt_preview`, `step_index`, `agent_actor`, `engineering_mode`, `module_kind`, `provider_kind`, `model_id`, `model_display_name`, `usage`, `system_prompt_tokens`, `declared_tool_count`, `tool_calls_emitted_count`, `ttft_ms`, `duration_ms`, `finish_status`).
- **`AgentTelemetryTurnSummary`**: `Identifiable, Codable, Hashable, Sendable` (`id: UUID` = `turnID`, `turnIndex: Int`, `promptPreview: String`, `agentActor: AgentActorTag`, `engineeringMode: AgentEngineeringMode`, `startedAt: Date`, `completedAt: Date?`, `isRunning: Bool`, `steps: [AgentTelemetryStepRecord]`, computed `aggregatedUsage: LLMTokenUsage`, `totalDurationMilliseconds: Int`, `totalToolCallsCount: Int`).
- **`AgentSessionTelemetrySnapshot`**: `Codable, Hashable, Sendable` (`sessionID: UUID`, `agentActor: AgentActorTag`, `turns: [AgentTelemetryTurnSummary]`, computed `totalUsage: LLMTokenUsage`, `totalDurationMilliseconds: Int`, `totalStepsCount: Int`, `totalToolCallsCount: Int`).

### 2.3. `SessionTelemetryStoring` (`Domain/Contracts/SessionTelemetryContracts.swift`)
```swift
public protocol SessionTelemetryStoring: Sendable {
    func appendStepRecord(_ record: AgentTelemetryStepRecord) async throws
    func loadStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag
    ) async throws -> [AgentTelemetryStepRecord]
    func truncateStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) async throws
}
```

### 2.4. `ContextGraphNode` & `ContextGraphSnapshot` Extensions (`ContextGraphDomainModels.swift`)
- `ContextGraphNode` adds `public let markdownTokens: Int` and `public let querySliceTokens: Int` (with default `0` in initializers for backward compatibility).
- `ContextGraphSnapshot` adds `public let systemPromptIndexTokens: Int`, `public let indexMarkdownTokens: Int`, and `public let totalMarkdownTokens: Int` (with default `0` in initializers for backward compatibility).

### 2.5. `InfoTileTagCategory` & `InfoTileBadgeKind` (`InfoTileDomainModels.swift`)
- `InfoTileTagCategory` adds:
  - `.tokens = "tokens"` (`Tokens` chip on `Context` tiles)
  - `.inputTokens = "inputTokens"` (`In` chip on `Telemetry` tiles)
  - `.cachedTokens = "cachedTokens"` (`Cached` chip on `Telemetry` tiles)
  - `.outputTokens = "outputTokens"` (`Out` chip on `Telemetry` tiles)
  - `.duration = "duration"` (`Turns / Steps · Xs` chip on `[SUM]` and `[TURN]` tiles)
- `InfoTileBadgeKind` adds:
  - `.telemetrySummary` (`[SUM]`)
  - `.telemetryTurn` (`[TURN]`)
- `InfoTileKind` adds:
  - `.telemetry` (styled with `theme.accentTeal` in `InfoTileKindStyle`)

---

## 3. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-feature-workspace]], [[mod-tests-suite]]
- **Contracts:** [[con-runtime-llm-models]], [[con-runtime-cognitive-state-graph]], [[con-runtime-context-graph]], [[con-runtime-sandbox]], [[con-agent-output-interactive-timeline]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

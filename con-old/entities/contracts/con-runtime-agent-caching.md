---
id: "contract:runtime.agent-caching"
entityType: "Contract"
title: "5-Contour Agent Caching & Analytics"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-10"
updated_at: "2026-11-10"
superseded_by: null
tags: ["agent-caching", "prefix-kv-cache", "observation-masking", "sha256-read-cache", "token-telemetry", "jsonl-ledger"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Telemetry/AgentTelemetryDomainModels.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/LLMPromptCacheWirePolicy.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/AnthropicToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/OpenAIToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/Cache/BranchPromptCacheCoordinator.swift"
  - "agentic-factory/Core/Runtime/Cache/ToolOutputReadCacheStore.swift"
  - "agentic-factory/Core/Runtime/Cache/CacheAwareContextCompactor.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveNodeChainExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/AgentCognitiveGraphRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+ExecutionEngine.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceTelemetryTileTreeBuilder.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.token-telemetry"
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.cognitive-state-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.context-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: 5-Contour Agent Caching System & Two-Tier Cache Analytics (`contract:runtime.agent-caching`)

> Spec-Driven Development (SDD) specification defining the native 5-contour agent caching architecture (`Server Prefix KV Cache`, `Branch Isolation`, `Progressive Disclosure`, `SHA-256 Read Cache`, and `Cache-Aware Observation Masking Compaction`) and the two-tier telemetry boundary (`Workspace -> Telemetry` concise UI summary vs full 5-contour `JSONL` analytical ledger).

---

## 1. Business Acceptance Criteria (`SDD AC-1 .. AC-7`)

### `AC-1` — Contour #1: Provider Wire Prefix KV-Cache & Canonical Serialization
- Outbound LLM payloads across all 5 supported providers (`Anthropic`, `OpenAI`, `Google Gemini`, `DeepSeek`, `OpenRouter`) serialize JSON dictionaries with `JSONSerialization.WritingOptions.sortedKeys` and sort `[AgentToolDefinition]` deterministically by `name` via `LLMPromptCacheWirePolicy` so Swift `Dictionary` hash randomization never mutates prefix bytes.
- **Anthropic Direct (`AnthropicToolWireCodec`):**
  - When `cacheHints?.isExplicitBreakpointEnabled != false`, places up to 3 `cache_control: {"type": "ephemeral"}` breakpoints:
    1. On the last tool definition in `tools`;
    2. On the `system` prompt block (`[{"type": "text", "text": systemPrompt, "cache_control": {"type": "ephemeral"}}]`);
    3. On the last content block of the last message in `messages` (rolling conversation history prefix).
- **OpenAI Direct (`OpenAIToolWireCodec`):**
  - When `provider` resolves to OpenAI Direct and `cacheHints?.promptCacheKey` is non-empty, injects `"prompt_cache_key": "<sha256>"` into the root JSON body for sticky GPU worker routing.
- **OpenRouter (`OpenAIToolWireCodec`):**
  - When `provider` resolves to OpenRouter and `modelIdentifier` targets Anthropic (`anthropic/` or `claude`) or Google Gemini (`google/` or `gemini`), transforms the `system` message and the final conversation message into content block arrays with `"cache_control": {"type": "ephemeral"}` on the final text block.
- **Google Gemini Direct & DeepSeek (`OpenAIToolWireCodec`):**
  - Preserves standard OpenAI-compatible payload structure with `.sortedKeys` so automatic implicit/disk prefix caching achieves maximum hit rates.

### `AC-2` — Contour #1 Lifecycle: 5-Minute Hot-Cache Pinning & `<context_graph_delta>`
- `BranchPromptCacheCoordinator` tracks prefix state per `(sessionID, actorTag, moduleKind)` using a standard automatic `300s` (`5m`) hot window (`AgentCacheTokens.hotCacheTTLSeconds`).
- **While Hot (`elapsed < 300s` since `lastStepCompletedAt`):**
  - Keeps `pinnedSystemPrompt` 100% frozen byte-for-byte even if `.context/` files changed during the turn (`write_file` / `edit_file`).
  - If the current `ContextGraphSnapshot` digest differs from `pinnedContextGraphDigest`, generates a compact `<context_graph_delta>` summary block and appends it to the tail of the latest user/tool message so the agent sees fresh architecture state without busting the server KV prefix.
- **When Cold (`lastStepCompletedAt == nil` or `elapsed >= 300s`):**
  - Refreshes `pinnedSystemPrompt` with the latest compiled system prompt and `.context/` index, sets `windowState = .coldExpired` (`cacheBustReason = .coldStart` or `.ttlExpired`), and signals `CacheAwareContextCompactor` that history compaction can run without penalty.

### `AC-3` — Contours #2 & #3: Branch Isolation & Progressive Disclosure Savings Accounting
- **Contour #2 (`branch_isolated_saved_tokens`):** Computed on each step as the token weight of messages held in sibling cognitive branches (`CognitiveBranchContextStore`) that were excluded from the active node's request context.
- **Contour #3 (`progressive_disclosure_saved_tokens`):** Computed on each step as `max(0, fullContextAndMCPTokenWeight - injectedIndexAndEagerToolsTokenWeight)` using `ContextGraphSnapshot.tokenUsageMetrics` (`totalMarkdownTokens - systemPromptIndexTokens`).

### `AC-4` — Contour #4: Deterministic `SHA-256` Read Cache (`read_file` & `query_context`)
- `ToolOutputReadCacheStore` deduplicates repeated read-only tool calls within the same active branch `(sessionID, actorTag, moduleKind)`:
  - For `read_file`: keys by `(canonicalRelativePath, startLine, endLine)` and compares the current on-disk file content `SHA-256` against the cached entry's `contentSHA256`.
  - For `query_context`: keys by `(resolvedNodeID, depth, includeAST)` and compares the fresh tool output `SHA-256` against the cached entry's `contentSHA256`.
- If the `SHA-256` matches an earlier uncompacted step `#N` in the same branch, replaces the bulky tool output with a compact deterministic stub:
  `[Cached unchanged (sha256: <shortHash>) — identical content already in context from step #<N>]`
  and records `readCacheSavedTokens = max(0, originalTokens - stubTokens)`.
- Any mutating tool (`write_file`, `edit_file`, `run_command`), `git revert`, compaction of step `#N`, or `Undo` (`rollbackToUserPrompt`) immediately invalidates affected entries.

### `AC-5` — Contour #5: Cache-Aware Context Compaction (`Deterministic Observation Masking`)
- `CacheAwareContextCompactor` runs **only** when:
  1. The server cache window has already cooled (`windowState == .coldExpired` and `stepIndex > 1` or multi-turn history exists), **or**
  2. Estimated branch input tokens exceed `AgentCacheTokens.compactionTokenThreshold` (`96,000` tokens).
- Never modifies `systemPrompt`, user prompts, assistant text/plans, `toolCalls` arrays, or the last `AgentCacheTokens.protectedRecentMessagesCount` (`6`) messages.
- For older tool-result messages (`toolCallID != nil`, `!isToolError`) whose `content.count >= AgentCacheTokens.minMaskingContentCharacters` (`1,200` chars), deterministically replaces `content` with a compact 2-line passport while preserving `toolCallID`, `toolName`, and `role` (`100%` `tool_use <-> tool_result` pairing integrity).

### `AC-6` — Two-Tier Analytics Boundary (`UI` vs `JSONL`)
- **UI Tier (`Workspace -> Telemetry`):**
  - Keeps the exact 4 harmonized chips (`In`, `Cached %`, `Out`, `Time/Model`) on `[SUM]`, `[TURN]`, and `[THK]/[DEC]/[EXC]` tiles.
  - Adds **only one localized summary line** inside the `i` (`infoTooltip`) passport and the `Cached` chip `detailItems`:
    - EN: `Saved Locally (Contours #2–#5): <X> tok`
    - RU: `Локально сэкономлено (Контуры #2–#5): <X> tok`
- **`JSONL` Tier (`telemetry-<agentCode>.jsonl` & `token-ledger.jsonl`):**
  - Persists the full `cache_analytics` object (`AgentStepCacheAnalytics`) on every `AgentTelemetryStepRecord` with 100% backward-compatible decoding (`decodeIfPresent` $\rightarrow$ `.zero`).

### `AC-7` — Synchronized `Undo` Rollback & Zero Magic Tokens
- `AgentKernel.rollbackToUserPrompt` (`Undo`) synchronously invalidates `BranchPromptCacheCoordinator` and `ToolOutputReadCacheStore` for the session alongside `JSONLTelemetryStore.truncateTurns`.
- All cache constants, thresholds, JSON keys, and stub formats live in `AgentCacheTokens` (`Domain`).

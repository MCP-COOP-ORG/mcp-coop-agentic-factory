---
id: "con:engine-runtime.five-contour-caching"
entityType: "Contract"
title: "Five-Contour Agent Caching & Dual-Write Telemetry Contract"
summary: "Server KV-prefix pinning, <context_graph_delta> tail updates, SHA-256 read deduplication, observation masking compaction, and OTel JSONL ledgers."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["prefix-kv-cache", "read-deduplication", "observation-masking", "telemetry-ledger"]
relations: []
---

# Five-Contour Agent Caching & Dual-Write Telemetry Contract

Server KV-prefix pinning, <context_graph_delta> tail updates, SHA-256 read deduplication, observation masking compaction, and OTel JSONL ledgers.

## 1. Scope & Boundary
- Defines the five cooperative token-saving contours per `(sessionID, actorTag, moduleKind)` and the two-tier analytical boundary between concise UI chips and full OpenTelemetry GenAI JSONL ledgers.

## 2. Contract Guarantees
- **C1 (Canonical Wire Prefix & Breakpoints — Contour #1):** Outbound JSON payloads enforce `.sortedKeys` and name-sorted tool arrays; Anthropic injects up to `3` `ephemeral` breakpoints (`tools`, `system`, tail message), OpenAI injects `prompt_cache_key` (`SHA-256`), and OpenRouter converts Anthropic/Gemini system and final blocks.
- **C2 (5-Minute Hot Prefix Window, Delta Tail & Branch LRU):** Within `300s` (`5m`) of `lastStepCompletedAt`, `pinnedSystemPrompt` stays byte-frozen; if `.context/` mutates mid-turn, a compact `<context_graph_delta>` block is appended to the user/tool tail instead of busting the system prefix, while `BranchPromptCacheCoordinator` bounds memory via `maxBranches` and `maxCompactedPassportsPerBranch` LRU quotas.
- **C3 (Branch & Progressive Savings Accounting — Contours #2 & #3):** Every step records `branch_isolated_saved_tokens` (excluded sibling `Thinking/Execution` branch history) and `progressive_disclosure_saved_tokens` (unloaded `.context/` Markdown + lazy MCP schemas).
- **C4 (Deterministic `SHA-256` Read Cache & 3D LRU Quota — Contour #4):** Repeated `read_file(path, start, end)` or `query_context(node, depth, ast)` calls matching an uncompacted step's `SHA-256` return `[Cached unchanged (sha256: <short>) — see step #N]`; `ToolOutputReadCacheStore` enforces 3-dimensional LRU caps (`maxBranches`, `maxEntriesPerBranch`, `maxTotalBytes`), and any file write, edit, command, revert, compaction, or `Undo` invalidates affected keys across all session agents.
- **C5 (Cache-Aware Observation Masking — Contour #5):** Automatic compaction runs only when the `5m` KV window is cold or input tokens exceed `96,000` (`8,000` in `Rate-Limited` mode), replacing non-error `tool_result` bodies `>= 1,200` chars with a 2-line passport while never mutating `systemPrompt`, user/assistant prose, `tool_use <-> tool_result` IDs, or the last `6` messages.
- **C6 (Dual-Write OTel JSONL & Synchronized Undo):** Each completed step writes `snake_case` telemetry + `cache_analytics` (`0o600`) to both `sessions/<id>/telemetry-<role>.jsonl` and global `telemetry/token-ledger.jsonl`; `Undo` atomically truncates undone `turnID`s in both ledgers and clears branch/read caches.

# 04 · Context Graph, 5-Contour Caching & Telemetry

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/04-context-caching-and-telemetry.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · **4. Context & Caching** · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Agents that explore repositories through blind `grep` loops burn massive token budgets, suffer architectural drift, and invalidate server KV-caches whenever a file changes mid-session. **MCP COOP** extracts code & graph intelligence into the autonomous **`EngineContext`** target (`< 15 ms` Swift AST + `Bundle.module` tech-stack detection), pairs it with **`EngineRuntime/Caching`** (5 contours) and **`EngineSandbox/Persistence`** (`JSONLTelemetryStore`), and surfaces live analytics in **`FeatureOrchestration` (`Context` & `Telemetry` tabs)**.

---

## 🕸️ Knowledge Retrieval & 5-Contour Caching Pipeline

```mermaid
flowchart TD
    subgraph GoT["Autonomous EngineContext Target (nonisolated)"]
        IDX["GraphScanner/ — index.md + mod-* / con-* / dec-* Nodes & 4-Contour Validator"]
        AST["SwiftAST/ — Zero-Dependency Lexical Scanner (Sub-15ms, #L Anchors)"]
        STK["TechStack/ (Bundle.module Signatures) + ObsidianBridge/"]
    end

    subgraph Cache["EngineRuntime/Caching — 5-Contour KV & Read Engine"]
        C1["#1 Server Prefix KV Pinning (5m Hot Window + context_graph_delta)"]
        C2["#2 Cognitive Branch Isolation ([THK] vs [EXC] & Squad)"]
        C3["#3 Progressive Disclosure (context_graph_index & Lazy MCP)"]
        C4["#4 Deterministic SHA-256 Read Cache (read_file & query_context)"]
        C5["#5 Cache-Aware Observation Masking Compaction"]
    end

    subgraph Audit["Telemetry & Rate-Limit Protection"]
        UI["FeatureOrchestration → Context & Telemetry Tabs ([SUM] → [TURN] → [THK/DEC/EXC])"]
        OTEL["EngineSandbox/Persistence — JSONLTelemetryStore (Session + Global token-ledger.jsonl)"]
        RL["EngineRuntime/LLM — 3-Contour Rate-Limit Mode (TPM Budget, Pacing & 429 Rotation)"]
    end

    GoT --> Cache --> Audit
```

---

## 🗺️ Autonomous `EngineContext` & `.context/` Graph (`SCHEMA.md` v2)

- **`EngineContext/GraphScanner`**: Organizes repository knowledge into `[INDEX]` (`index.md`), `[MOD]` (modules), `[CON]` (SDD contracts), `[DEC]` (bi-temporal decision logs), and `[DOM]` (domain entities) across multi-root discovery (`.context`, `.mcp-coop/context`, `.agents/context`, `docs/context`, `context`), verifying `missingSourceFile`, `brokenRelation`, `untrackedProjectFile`, and `indexDrift` on every edit, checkout switch, or `Undo`.
- **`EngineContext/SwiftAST` (`< 15 ms`)**: Zero-dependency lexical state machine extracting `struct`, `class`, `actor`, `enum`, `protocol`, `extension`, and `func` signatures with 1-based `#L` line anchors via `query_context(node_id, depth, include_ast)`.
- **`EngineContext/TechStack` & `ObsidianBridge`**: Detects project stacks using `tech-stack-signatures.json` loaded via `Bundle.module`, syncs `.context/.obsidian/graph.json` (`Open in Obsidian`), and exposes an **A/B `Context Graph Mode` toggle** (`Enabled` / `Disabled`) in `FeatureSettings`.

---

## ⚡ 5-Contour Agent Caching System (`EngineRuntime/Caching`)

| Contour | Mechanism | How It Saves Tokens & Latency |
| :--- | :--- | :--- |
| **#1 · Server Prefix KV-Cache** | Canonical `.sortedKeys` JSON + sorted tool arrays; Anthropic `ephemeral` breakpoints, OpenAI `prompt_cache_key`, OpenRouter block caching; **`300s` (`5m`) hot prompt pinning**. | Freezes `pinnedSystemPrompt` byte-for-byte while hot; if `.context/` changes mid-turn, appends a tiny `<context_graph_delta>` to the tail message instead of busting the server KV prefix. |
| **#2 · Branch Isolation** | Separate conversation windows per cognitive organ (`.thinking` vs `.execution`) and per resident subagent (`SA-1..4`). | Raw compiler output and multi-file search traces never inflate `[THK]` input payloads. |
| **#3 · Progressive Disclosure** | Compact `<context_graph_index>` XML map + on-demand `query_context` + lazy MCP catalog (`> 20` tools). | Avoids dumping thousands of lines of Markdown and tool schemas on Turn 1; `FeatureOrchestration → Context` tiles audit exact `Direct .md` vs `Graph Slice` token weights. |
| **#4 · `SHA-256` Read Cache** | Content-hash deduplication across `read_file`, `query_context`, and preloaded `@`-mentions, invalidated automatically on writes/reverts/`Undo`. | Replaces duplicate unchanged reads in the same branch with a 1-line `[Cached unchanged (sha256: ...)]` stub. |
| **#5 · Cache-Aware Compaction** | Deterministic observation masking of older bulky tool results (`>= 1,200` chars) while preserving the last `6` messages and `100%` `tool_use ↔ tool_result` pairing. | Runs **only** when the 5-minute KV cache has already cooled or branch input exceeds `96,000` tokens — never prematurely destroying a hot server prefix. |

---

## 📊 End-to-End Telemetry (`JSONLTelemetryStore`) & Rate-Limit Mode

- **`FeatureOrchestration → Telemetry` Tree**: Displays `[SUM]` (Session Summary) → `[TURN]` (User Prompt Flow) → `[THK]` / `[DEC]` / `[EXC]` (LLM Steps) with 4 harmonized chips (`In`, `Cached %`, `Out`, `Duration / Model · Tools`) and analytical passports (`TTFT ms`, `tok/s`, `Reasoning Tokens`, and `Saved Locally (Contours #2–#5)`).
- **Dual-Write OpenTelemetry GenAI `JSONL` (`EngineSandbox/Persistence`)**: `JSONLTelemetryStore` normalizes OpenAI, Anthropic, Gemini, DeepSeek, and `Decisions API` usage into `snake_case` OTel records written to both per-session `telemetry-<agentCode>.jsonl` (truncated cleanly on `Undo`) and `~/.mcp-coop/telemetry/token-ledger.jsonl` for `DuckDB`, `Polars`, or `Pandas`.
- **Unified `API Rate-Limit Mode`**: Switching from `Unlimited` to `Rate-Limited` in `Settings → Models` activates `8,000`-token observation compaction, 60-second sliding `RPM`/`TPM` pacing per model, and automatic ready-model chain rotation + `429` cooldown retry.

---

<p align="left">
  ← <a href="03-harness-and-mcp.md">03. Harness Wizard & MCP</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="05-security-and-sandboxes.md">05. Zero-Trust Security & Sandboxes →</a>
</p>

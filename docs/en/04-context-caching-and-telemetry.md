# 04 · Context Graph, 5-Contour Caching & Telemetry

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/04-context-caching-and-telemetry.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · **4. Context & Caching** · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Agents that explore repositories through blind `grep` loops burn massive token budgets, suffer architectural drift, and invalidate server KV-caches whenever a file changes mid-session. **Agentic Factory** combines a **self-validating in-memory `.context/` Graph-of-Thought (`< 15 ms` Swift AST)** with a **5-contour caching engine** and **OpenTelemetry GenAI `JSONL` analytics**.

---

## 🕸️ Knowledge Retrieval & 5-Contour Caching Pipeline

```mermaid
flowchart TD
    subgraph GoT[".context/ Graph-of-Thought & AST"]
        IDX["index.md + mod-* / con-* / dec-* Nodes"]
        AST["Zero-Dependency Swift AST Scanner (Sub-15ms)"]
        VAL["4-Contour Validator + Live Obsidian Bridge"]
    end

    subgraph Cache["5-Contour Token & KV-Cache Engine"]
        C1["#1 Server Prefix KV Pinning (5m Hot Window + context_graph_delta)"]
        C2["#2 Cognitive Branch Isolation ([THK] vs [EXC] & Squad)"]
        C3["#3 Progressive Disclosure (context_graph_index & Lazy MCP)"]
        C4["#4 Deterministic SHA-256 Read Cache (read_file & query_context)"]
        C5["#5 Cache-Aware Observation Masking Compaction"]
    end

    subgraph Audit["3-Level Telemetry & Rate-Limit Protection"]
        UI["Workspace → Telemetry ([SUM] → [TURN] → [THK/DEC/EXC])"]
        OTEL["Dual-Write OTel GenAI JSONL (Session + Global token-ledger.jsonl)"]
        RL["3-Contour Rate-Limit Mode (TPM Budget, Sliding Pacing & 429 Rotation)"]
    end

    GoT --> Cache --> Audit
```

---

## 🗺️ Self-Validating `.context/` Graph-of-Thought (`SCHEMA.md` v2)

- **Closed Architectural Ontology**: Organizes repository knowledge into `[INDEX]` (`index.md`), `[MOD]` (modules), `[CON]` (SDD contracts), `[DEC]` (bi-temporal decision logs), and `[DOM]` (domain entities) across multi-root discovery (`.context`, `.mcp-coop/context`, `.agents/context`, `docs/context`, `context`).
- **Zero-Dependency Swift AST Indexing (`< 15 ms`)**: Lexical state machine extracts `struct`, `class`, `actor`, `enum`, `protocol`, `extension`, and `func` signatures with 1-based `#L` line anchors, serving bounded subgraphs on demand via `query_context(node_id, depth, include_ast)`.
- **4 Automated Integrity Contours**: Continuously verifies `missingSourceFile`, `brokenRelation`, `untrackedProjectFile`, and `indexDrift` on every edit, checkout switch, or `Undo` — while auto-syncing `.context/.obsidian/graph.json` (`Open in Obsidian`) and exposing an **A/B `Context Graph Mode` toggle** (`Enabled` / `Disabled`) in `Settings → Models`.

---

## ⚡ 5-Contour Agent Caching System

| Contour | Mechanism | How It Saves Tokens & Latency |
| :--- | :--- | :--- |
| **#1 · Server Prefix KV-Cache** | Canonical `.sortedKeys` JSON + sorted tool arrays; Anthropic `ephemeral` breakpoints, OpenAI `prompt_cache_key`, OpenRouter block caching; **`300s` (`5m`) hot prompt pinning**. | Freezes `pinnedSystemPrompt` byte-for-byte while hot; if `.context/` changes mid-turn, appends a tiny `<context_graph_delta>` to the tail message instead of busting the server KV prefix. |
| **#2 · Branch Isolation** | Separate conversation windows per cognitive organ (`.thinking` vs `.execution`) and per resident subagent (`SA-1..4`). | Raw compiler output and multi-file search traces never inflate `[THK]` input payloads. |
| **#3 · Progressive Disclosure** | Compact `<context_graph_index>` XML map + on-demand `query_context` + lazy MCP catalog (`> 20` tools). | Avoids dumping thousands of lines of Markdown and tool schemas on Turn 1; `Context` tiles audit exact `Direct .md` vs `Graph Slice` token weights. |
| **#4 · `SHA-256` Read Cache** | Content-hash deduplication across `read_file`, `query_context`, and preloaded `@`-mentions, invalidated automatically on writes/reverts/`Undo`. | Replaces duplicate unchanged reads in the same branch with a 1-line `[Cached unchanged (sha256: ...)]` stub. |
| **#5 · Cache-Aware Compaction** | Deterministic observation masking of older bulky tool results (`>= 1,200` chars) while preserving the last `6` messages and `100%` `tool_use ↔ tool_result` pairing. | Runs **only** when the 5-minute KV cache has already cooled or branch input exceeds `96,000` tokens — never prematurely destroying a hot server prefix. |

---

## 📊 End-to-End Telemetry & 3-Contour Rate-Limit Mode

- **3-Level `Workspace → Telemetry` Tree**: Displays `[SUM]` (Session Summary) → `[TURN]` (User Prompt Flow) → `[THK]` / `[DEC]` / `[EXC]` (LLM Steps) with 4 harmonized chips (`In`, `Cached %`, `Out`, `Duration / Model · Tools`) and rich `i` analytical passports (`TTFT ms`, `tok/s`, `Reasoning Tokens`, and `Saved Locally (Contours #2–#5)`).
- **Dual-Write OpenTelemetry GenAI `JSONL`**: Normalizes OpenAI, Anthropic, Gemini, DeepSeek, and `Decisions API` usage into `snake_case` OTel records written to both per-session `telemetry-<agentCode>.jsonl` (truncated cleanly on `Undo`) and `~/.mcp-coop/telemetry/token-ledger.jsonl` for `DuckDB`, `Polars`, or `Pandas`.
- **Unified `API Rate-Limit Mode`**: Switching from `Unlimited` to `Rate-Limited` in `Settings → Models` activates (1) tight `8,000`-token observation compaction for narrow TPM tiers, (2) 60-second sliding `RPM`/`TPM` pacing per model, and (3) automatic ready-model chain rotation + `429` cooldown retry without failing the turn.

---

<p align="left">
  ← <a href="03-harness-and-mcp.md">03. Harness Wizard & MCP</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="05-security-and-sandboxes.md">05. Zero-Trust Security & Sandboxes →</a>
</p>

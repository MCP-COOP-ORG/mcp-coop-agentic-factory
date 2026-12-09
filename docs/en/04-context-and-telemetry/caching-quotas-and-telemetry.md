# Caching, Quotas & Telemetry Observatory

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · **04. Context & Telemetry** · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Autonomous coding sessions can burn through API budgets and hit provider rate limits surprisingly fast — especially when every tool call resends the entire conversation history or accidentally invalidates your provider's server-side prompt cache. **MCP COOP** attacks token economics from two sides: a **5-contour caching engine** that automatically freezes hot prefixes and deduplicates redundant reads, and a **3-zone Telemetry Observatory** that gives you honest, real-time visibility into every token, dollar, latency spike, and model quota ring.

Instead of estimating costs with guesswork or letting a surprise `429` error abort a 20-step refactor, MCP COOP streams live HTTP rate-limit headers from your providers alongside your configured per-model **RPM** (requests per minute), **TPM** (tokens per minute), and **RPD** (requests per day, persisted across restarts with automatic `00:00 UTC` rollover). When pricing or legacy metrics are not configured, the Observatory displays a clean, honest em-dash (`—`) rather than fabricated numbers — and dollar savings reflect strictly verified server `cacheRead` tokens.

```mermaid
flowchart TD
    subgraph Cache["5-Contour Caching Engine"]
        C1["#1 Server Prefix KV Pinning\n300s Hot Window + Tail Deltas"]
        C2["#2 Cognitive Branch Isolation\nThinking vs Execution vs Hired Specialists"]
        C3["#3 Progressive Disclosure\nContext Map + Lazy MCP (>20)"]
        C4["#4 SHA-256 Read Cache\nInstant Mutation Invalidation"]
        C5["#5 Cache-Aware Compaction\nCold-Only / >80% Masking"]
    end

    subgraph Obs["3-Zone Telemetry Observatory"]
        Z1["Zone 1 · Overlapping N+1 Turn Split Chart + Summary Bar"]
        Z2["Zone 2 · Concentric Model Quota Rings (Pin & Drag-and-Drop)"]
        Z3["Zone 3 · Tokens & Harness · Caching Health · Execution & Reliability"]
    end

    Cache --> Obs
```

---

## Real-World User Cases

### 1. Diagnosing Token Burn & Inspecting a Specific Turn's Execution Steps
1. Open **Orchestration Deck → Telemetry** during or after a multi-step session. All three vertical zones fit cleanly inside a standard `1200×760` window with zero scrolling until you expand a turn trace; brand-new sessions display truthful zeroed metrics and bound slot models rather than an empty placeholder.
2. In **Zone 1 (Turn Split Chart)**, toggle between **Agents** and **Models** in the chart header. Each turn renders overlapping bars across an 8-color Light/Dark palette (`Total` back layer + individual series layers), paired with an independent **Summary** bar on the right.
3. Hover over any bar layer to float a compact **Liquid Glass** capsule pill above your pointer showing exact token counts for that layer.
4. Click any turn bar to scope all three bottom analytics cards to that single turn and expand its sequential **Thinking / Decision / Execution step trace** — showing exact TTFT (time to first token), generation velocity (`tok/s`), tool durations, and cache hits. Click **Summary** or the reset button in the chart header to return to full-session totals.

### 2. Monitoring Live `RPM` / `TPM` / `RPD` Quota Rings & Resetting Daily Counters
1. In **Zone 2 (Model Quota Rings)**, each model card renders **2 to 3 concentric Apple Health–style rings**:
   - **Outer ring:** Bottleneck remaining capacity (`min remaining %` across live provider HTTP headers or your configured `RPM`/`TPM`/`RPD`, falling back to configured context window or truthful session share).
   - **Middle ring** *(shown only when both quotas and context window are configured, never duplicating)*: Remaining **Context Window** headroom.
   - **Inner ring:** **Server Cache Hit %** for that model.
2. Click any model card to filter the bottom analytics deck to that model and dim non-matching chart layers. Pin your primary models to the left or drag-and-drop cards to reorder them; click the ribbon's reset icon to clear the model filter.
3. Click the trailing details icon on a model card to open the **Quota Breakdown** popover — inspect live `RPM`, `TPM`, and `RPD` progress bars, context window fill, cache hit %, and session cost (`$`). If you rotated an API key or received a quota increase mid-day, click **Reset RPD** to zero the local daily counter immediately.

### 3. Preventing `429` Interruptions & Running Cross-Project Cost Analytics
1. Open **Settings → Models**, expand a model's metadata section, and enter its **RPM**, **TPM**, **RPD**, **Context Window**, and **`$/1M` input / output / cached** rates. Saving immediately updates your local quota baselines in the Observatory.
2. Even when global **API Rate-Limit Mode** is set to **Unlimited**, configured per-model limits automatically pace requests, rotate to the next ready fallback model at `100% RPD` (or stop cleanly with a daily-quota notice without charging preflight/network errors), and trigger proactive `>80%` context compaction before hitting the next model's context ceiling.
3. On strict tier-1 API keys, switch **Settings → General → API Rate-Limit Mode** to **Rate-Limited** to enable tighter observation compaction (`8,000`-token threshold), 60-second sliding `RPM`/`TPM` pacing, and automatic `429` cooldown rotation.
4. For monthly finance or engineering reports across all projects, query `~/.mcp-coop/telemetry/token-ledger.jsonl` directly in `DuckDB`, `Polars`, or `Pandas` — every step is logged in normalized OpenTelemetry GenAI `snake_case` JSONL.

---

## Complete Reference & Under the Hood

### The 5-Contour Caching System

| Contour | Mechanism | How It Saves Tokens & Latency |
| :--- | :--- | :--- |
| **#1 · Server Prefix KV Pinning** | Canonical sorted-key JSON payloads, sorted tool arrays, provider cache breakpoints (Anthropic `ephemeral`, OpenAI `prompt_cache_key`, OpenRouter block caching), and a **`300s` (`5m`) hot prompt window**. | Freezes the system prompt and tool schemas byte-for-byte while hot. Mid-session Context Graph edits append a tiny `<context_graph_delta>` at the tail instead of busting the server KV prefix. |
| **#2 · Cognitive Branch Isolation** | Separate conversation windows per cognitive role (**Thinking** vs **Execution**) and per hired specialist agent. | Raw compiler errors and multi-file search outputs stay inside **Execution** (or the specialist branch) and never inflate **Thinking** planning prompts. |
| **#3 · Progressive Disclosure** | Compact Turn-0 `<context_graph_index>`, on-demand `query_context`, and lazy MCP catalog (`> 20` active tools). | Avoids dumping massive documentation and tool schemas on Turn 1. |
| **#4 · `SHA-256` Read Cache** | Content-hash deduplication across `read_file`, `query_context`, and `@`-mentions with 3D LRU quotas (`maxBranches`, `maxEntriesPerBranch`, `maxTotalBytes`); auto-invalidated on writes, reverts, or `Undo`. | Replaces duplicate unchanged file reads in the same branch with a 1-line `[Cached unchanged]` stub. |
| **#5 · Cache-Aware Compaction** | Deterministic observation masking of older bulky tool results (`>= 1,200` chars) while preserving the last **6** messages and 100% `tool_use ↔ tool_result` pairing. | Triggers **only** when the 5-minute KV cache has already cooled, input exceeds `>80%` of the model's context window (`96,000` default cap), or Rate-Limit Mode is active — never prematurely destroying a hot prefix. |

### Telemetry Observatory 3-Zone Metrics Reference

| Zone / Card | Exact Metrics & Behavior |
| :--- | :--- |
| **Zone 1 · Turn Split Chart** | Flush-left `14pt` overlapping `N+1` turn bars (`Total` back layer + descending per-series layers) + independent `Summary` bar; `Agents` / `Models` toggle; hover Liquid Glass pill; click-to-filter turn + expandable **Thinking / Decision / Execution** step trace. |
| **Zone 2 · Model Quota Rings** | Adaptive 2–3 concentric rings (`Bottleneck Remaining %`, optional `Context Window`, `Cache Hit %`), Pin & Drag-and-Drop ordering, click-to-filter model, Quota Breakdown popover (`RPM`/`TPM`/`RPD` bars, cost `$`, manual `Reset RPD`). |
| **Card 1 · Tokens & Harness** | `Total`, `Cost`, `Saved $` (strictly from `cacheReadInputTokens`), `Burn/Turn`, `System Prompt` tokens & `%`, `Harness Tools` emitted vs declared, `Uncached`, `Out / Reasoning`, and single-row **Thinking / Decision / Execution** split. |
| **Card 2 · Caching & Prefix Health** | `Server Cache Hit %`, all 5 cache contours, `Cache Read / Cache Write`, `Hot / Cold` prefix state, and explicit `Cache Bust` reasons. |
| **Card 3 · Execution & Reliability** | `Steps / Ops`, `TTFT` average & `P95`, `LLM vs Tools` time split, `Tool Success %`, `Steps/Turn`, and `Failover / Err / Undo` counters. |

### Quota Precedence & Persistence Rules

| Rule | Behavior |
| :--- | :--- |
| **Header Precedence** | Live provider HTTP rate-limit headers (`x-ratelimit-*`, `anthropic-ratelimit-*`, `retry-after`) always take precedence and are never downgraded by local window estimates. |
| **UTC Daily RPD Store** | Persisted in `~/.mcp-coop/telemetry/daily-model-quotas.json` (`0o600`) with automatic rollover at **`00:00 UTC`** and manual `Reset RPD` override. |
| **Honest Em-Dash (`—`)** | Unconfigured USD pricing or legacy JSONL entries missing `tool_duration_ms` / `tool_failures_count` render a stable em-dash (`—`) with zero layout shift and zero fabricated figures. |
| **Dual-Write OTel JSONL** | Writes normalized `snake_case` OpenTelemetry GenAI records to both per-session `telemetry-<agent>.jsonl` (rewound cleanly on `Undo`) and global `~/.mcp-coop/telemetry/token-ledger.jsonl`. |

---

<p align="left">
  ← <a href="context-graph-mission-map.md">Context Graph Mission Map</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="model-readiness-and-evals.md">Model Readiness Probes & Eval Cases →</a>
</p>

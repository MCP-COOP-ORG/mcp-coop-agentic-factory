# Model Readiness Probes & Eval Cases

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · **04. Context, Telemetry & Evals** · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Switching to a new LLM — or pointing to a local Ollama/LM Studio server or custom proxy — often fails in subtle ways *only after* you are ten minutes into a real task: an API key typo, a model that drops required JSON tool arguments, or an endpoint that does not support parallel tool calls. Likewise, when an agent makes a mistake on your codebase and you hit **Undo**, that lesson usually disappears forever instead of helping you compare whether a newer model handles the same task better.

**MCP COOP** solves both problems with two lightweight, user-friendly quality loops:
1. **Save-Gated Model Readiness Probes:** Every time you add a model or change its provider, identifier, slot role, or API key in **Settings → Models**, MCP COOP runs a fast, low-token capability check tailored to that slot (**Thinking**, **Decision**, or **Execution**) and saves a visible **Readiness Passport** — without ever locking you out of saving offline or custom endpoints (**Soft Gate**).
2. **Golden Dataset & Eval Cases:** Real friction points (an **Undo**, a repeating **Foreman** loop, a malformed tool call, or any entry you flag in **Diagnostics → Logs**) are automatically captured — with all secrets scrubbed first — into your local **Eval Cases** catalog so you can inspect, export, and A/B-benchmark models safely via `make eval`.

```mermaid
flowchart LR
    Save["Save Model in\nSettings → Models"] --> Probe["Role-Specific Readiness Probe\n(Connectivity · Planning · Decisions · Tools)"]
    Probe --> Gate{"Soft Gate Review"}
    Gate -->|"Pass"| Apply["Apply Model\n(Verified Passport)"]
    Gate -->|"Warning / Offline"| Anyway["Apply Anyway / Retry / Cancel\n(Honest Warning/Failed Badge)"]

    Work["Daily Coding Sessions"] --> Capture["Auto-Capture & Manual Flag\n(Undo · Foreman · Tool Error · Logs)"]
    Capture --> Scrub["Zero-Secret Redaction\n(Strips API Keys & Tokens)"]
    Scrub --> Golden["Settings → Eval Cases\n(Local Golden Dataset)"]
    Golden --> Bench["Headless A/B Benchmark\n(make eval — Isolated Copy)"]
```

> [!TIP]
> **Never blocked on local servers:** If your local Ollama or LM Studio server is currently stopped, the readiness probe will report a connectivity failure — you can still click **Apply Anyway** to save your configuration and test it later once the server is running.

---

## Real-World User Cases

### 1. Verifying a New Model Before Relying on It
1. Press **`⌘,`** and open **Models**.
2. Add a new model (for example, a fast coding model assigned to **Execution**) and click **Save**.
3. MCP COOP runs a short sequence of low-token probes off the main thread:
   - **Connectivity** — checks that the endpoint and Keychain API key respond cleanly.
   - **Tool Schema Compliance** — verifies the model emits valid JSON matching required tool parameters.
   - **Parallel Tool Calling** — checks whether the model can issue multiple independent tool calls in one turn.
4. Review the inline readiness card:
   - Click **Apply Model** when all checks pass.
   - Click **Apply Anyway** if a check shows a warning or if you are configuring an offline local model.
   - Click **Retry** after fixing a typo or starting your local server, or **Cancel** to return to the form without losing your edits.
5. Cosmetic edits (renaming a model, toggling default, or updating quotas and `$/1M` pricing) save immediately while keeping your existing passport intact.

### 2. Turning a Real Mistake into a Reusable Eval Case
1. Suppose an agent misunderstands a refactor and you click **Undo** in Conveyor Chat, or hits a repeating tool error.
2. In the background, MCP COOP automatically captures the scenario, strips any secrets (`sk-*`, `ghp_*`, `Bearer` tokens, Keychain keys), deduplicates it, and adds it to your local **Golden Dataset**.
3. You can also flag any specific incident manually: open the right sidebar's **Logs** tab and click the regression flag icon on an entry.
4. Open **`⌘,` → Eval Cases** to browse captured cases by source (`Undo`, `Foreman`, `Tool Error`, `Manual`), inspect details, delete noise, or export your curated set.

### 3. Quick In-App A/B Regression Guard & Headless `make eval`
1. Inside **Settings → Eval Cases** or the **Telemetry Observatory** (`Telemetry` tab), click **Run Quick A/B Check** to run a fast, 100% offline regression sweep over your latest Golden Cases (up to `5`) plus the built-in adversarial safety suite (`0` LLM network spend).
2. Click **Set as Baseline** to save the current report under `~/.mcp-coop/evals/<project-hash>/baseline.json` (never writing into your repository). Subsequent quick checks immediately display a compact **Improved / Neutral / Regression** verdict, `pass@1` delta, `tokenDelta`, `fixed`/`regressed` case counts, and `safetyBlockRate`.
3. For full live model comparisons on isolated workspace clones, run `make eval` from Terminal (for example, `make eval LIVE=1 MODEL=<model-id>`) — your real working tree is never touched.

---

## Complete Reference & Under the Hood

### What Each Cognitive Slot Probe Checks

| Cognitive Slot | Probe Steps Executed on Save | Why It Matters |
| :--- | :--- | :--- |
| **Thinking** | `Connectivity` → `Structured Planning` | Ensures the planner can produce structured multi-step reasoning reliably. |
| **Decision** | `Connectivity` → `Decision Routing` | Verifies zero-token Decisions API compatibility (or closed-set routing fallback). |
| **Execution** | `Connectivity` → `Tool Schema Compliance` → `Parallel Tool Calling` | Confirms the coding model follows strict tool schemas and can fan out parallel calls cleanly. |

### Golden Dataset Capture Sources & Privacy Guarantees

| Guarantee | Behavior |
| :--- | :--- |
| **4 Capture Sources** | Automatic capture on `Undo`, `Foreman Loop`, and `Tool Schema Error`, plus 1-click `Manual` flagging from **Diagnostics → Logs**. |
| **Zero-Secret Redaction** | Every case is scrubbed before hitting disk (`~/.mcp-coop/evals/golden-cases.jsonl`), stripping known Keychain secrets, `sk-*`, `sk-ant-*`, `AIza*`, `ghp_*`, `Bearer`, and `x-goog-api-key`. |
| **Isolated Replay** | `make eval` clones the target repository into a temporary workspace and deletes it automatically on completion or cancellation. |
| **100% Offline CI Separation** | Live model probes and `make eval` never run inside `make verify`, keeping normal verification fast, offline, and free of API spend. |

### Useful `make eval` Parameters

| Option | Purpose |
| :--- | :--- |
| `LIVE=1` | Replay cases against live configured models instead of offline fixtures. |
| `SUITE=<name>` | Run a specific suite (e.g., golden cases, squad handoffs, or 4-vector prompt-injection safety suite). |
| `MODEL=<id>` | Target a specific model from your catalog. |
| `BASELINE=<path>` / `COMPARE_BASELINE=<path>` | Save a baseline report or compute an A/B diff (`Improved`, `Neutral`, `Regression`). |
| `RUNS=<N>` / `MAX_TASKS=<N>` / `TIMEOUT=<sec>` | Control repeated trials (`pass^k`), task count, and per-task timeout bounds. |

---

<p align="left">
  ← <a href="caching-quotas-and-telemetry.md">Caching, Quotas & Telemetry</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../05-security-and-sandboxes/zero-trust-and-seatbelt.md">Zero-Trust & Seatbelt →</a>
</p>

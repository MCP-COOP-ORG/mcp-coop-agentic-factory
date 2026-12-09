# Cognitive Engine: Loop vs Graph

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · **02. Agents** · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context, Telemetry & Evals](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Most AI coding tools force every request — from a one-line typo fix to a cross-module refactor — through a single linear chat loop. On small edits that works fine, but on complex engineering tasks a single stream quickly breaks down: verbose compiler errors flood the model's reasoning window, ambiguous requirements lead to wasted edits, and repeated tool failures spiral into expensive retry loops.

**MCP COOP** gives you two purpose-built engineering gears — **Loop Mode** and **Graph Mode** — backed by three dedicated cognitive model slots (**Thinking**, **Decision**, and **Execution**) and an automatic **Model Failover Chain**. In **Loop Mode**, a single streamlined execution path delivers low-latency turnaround for focused changes. In **Graph Mode**, reasoning (**Thinking**) and hands-on coding (**Execution**) run in isolated context branches so noisy build logs and multi-file edits never pollute architectural thinking. Whenever a task hits ambiguity, a risky command, or a repeating error loop, the **Decision** gate evaluates the situation in milliseconds without generating a single token of prose — asking you a targeted clarifying question or triggering a clean replan.

```mermaid
flowchart TD
    Prompt["Your Prompt"] --> Mode{"Engineering Mode"}

    Mode -->|"Loop Mode"| Loop["Turn 1: Thinking → Steps 2..N: Execution\nFast single-stream execution"]
    Mode -->|"Graph Mode"| THK["Thinking & Design\nClean context, read-only tools"]

    THK <-->|"Instant arbitration (0 output tokens)"| DEC["Decision Gate\nSafety · Ambiguity · Loop Guard"]
    DEC -->|"Low confidence"| Clarify["Short-Circuit Clarifying Question"]
    THK -->|"Approved plan"| EXC["Execution Branch\nEdits, shell & build logs isolated"]
    EXC -->|"2+ consecutive errors"| Foreman["Foreman Gate (Decision)\nContinue or Abort & Replan"]
    Foreman -->|"Architectural blocker"| THK
```

> [!TIP]
> **When to switch gears:** Start in **Loop Mode** for quick, localized edits where speed matters most. Switch to **Graph Mode** whenever a task touches multiple files, requires running test suites repeatedly, or involves architectural trade-offs where you want **Thinking** to stay completely free of raw build output.

---

## Real-World User Cases

### 1. Choosing Loop Mode for Fast, Localized Fixes
1. You spot a broken edge case in a single file and want a quick fix without multi-stage overhead.
2. In **Orchestration Deck → Pipeline** (or **Settings → General**), verify that the live mode switch is set to **Loop**.
3. Send your prompt with `@` pointing directly to the file or symbol.
4. Step 1 routes through your **Thinking** model to understand the request and pick the first tool call; Steps `2..N` execute edits and checks directly through **Execution** in one continuous stream.
5. Even in Loop Mode, the **Foreman Gate** watches for repeated tool failures and steps in if the loop gets stuck.

### 2. Switching to Graph Mode for Multi-Module Refactoring
1. You need to redesign an interface across six files, update unit tests, and resolve cascading compiler errors.
2. Click the live **Loop / Graph** switcher on the **Coordinator** card in **Pipeline** and select **Graph**.
3. Now **Thinking** and **Execution** operate on strictly separated conversation histories. While **Execution** is active, direct file-writing and shell tools are gated out of **Thinking** — keeping your planner strictly read-only and focused on architecture.
4. **Thinking** delegates a focused coding step to **Execution**, which performs edits, runs builds, and absorbs raw compiler diagnostics inside its own isolated branch before returning a concise summary.
5. If **Execution** encounters **two or more consecutive tool errors**, the stateless **Foreman Gate** evaluates the failure pattern instantly — deciding whether to let **Execution** attempt one more fix or abort immediately with an architectural blocker signal so **Thinking** can revise the plan.
6. If **Thinking** detects underspecified requirements and consults **Decision**, a **Short-Circuit Escalation** pauses execution and surfaces a clarifying question card directly in your chat before any code is modified.

### 3. Pairing High-Reasoning Planners with Fast Executors & Automatic Failover
1. Open **Orchestration Deck → Pipeline** and look at the bottom row of three cognitive model slots: **Thinking**, **Decision**, and **Execution**.
2. Click any slot card to open its **Model Chain Popover**, where available models are sorted by readiness passport, quota health, and cooldown status.
3. Build a tailored chain for each slot:
   - **Thinking:** Put a deep reasoning model first for architecture and planning, backed by a secondary reasoning model.
   - **Execution:** Put a fast, high-throughput coding model first for rapid file edits and test loops, with one or two fallback models underneath.
   - **Decision:** Assign a calibrated Decisions-capable model (Google Gemini or OpenRouter Decisions endpoint).
4. Drag models inside the popover to adjust fallback priority, or click **Reset to Global** if you previously applied a session-only override.
5. If your primary provider returns HTTP `429`, hits its configured daily `RPD` limit, or experiences a transient outage, MCP COOP displays a live **`Cooldown Xs`** or **`Fallback`** badge on the slot card and automatically rotates to the next ready model in the chain — preserving your turn seamlessly.

---

## Complete Reference & Under the Hood

### Engineering Modes Comparison

| Aspect | Loop Mode | Graph Mode |
| :--- | :--- | :--- |
| **Best For** | Quick bug fixes, localized edits, single-file tweaks, rapid exploration. | Multi-file features, architectural refactors, long build-and-test cycles. |
| **Context Window** | Single unified turn stream (Step 1 **Thinking**, Steps `2..N` **Execution**). | Isolated **Thinking** and **Execution** conversation branches per agent. |
| **Tool Boundaries** | Standard role tools available throughout the loop. | Direct `write_file` and `run_command` tools are gated out of **Thinking** while **Execution** is active. |
| **User Escalation** | Optional **Decision** consultation + Foreman regression guard. | Full **Thinking ⇄ Decision → Execution** arbitration; **Execution** never bypasses **Thinking** to message you directly. |
| **KV-Cache Impact** | Minimal overhead for short turns. | Keeps **Thinking** input payloads small and cache-warm across long multi-step executions. |

### System One Decision Gate

| Property | Behavior & Guarantees |
| :--- | :--- |
| **Zero Output Tokens** | Uses non-generative Decisions endpoints (**Google Gemini** `/v1beta/decisions` and **OpenRouter** `/api/alpha/decisions`) with calibrated `noul`, `choice`, and `score` primitives (`0` generated output tokens). |
| **100% Stateless Isolation** | Never receives full chat history or untrusted prior tool outputs when classifying shell command safety — neutralizing indirect prompt injection (`OWASP ASI01`). |
| **Strict Model Isolation** | The **Decision** slot never silently substitutes a generative default chat model. If no Decisions-capable model is configured, the slot stays honestly empty without hidden fallback. |
| **Three Built-In Gates** | **Short-Circuit Clarification** (pauses to ask you when confidence is low), **Command Safety Classification** (screens risky shell pipelines), and **Foreman Loop Guard** (interrupts `2+` repeating tool failures). |

### Model Chains, Rate-Limit Modes & Failover

| Control / Setting | Behavior & Limits |
| :--- | :--- |
| **Per-Slot Model Chains** | Each cognitive slot (**Thinking**, **Decision**, **Execution**) supports an ordered list of primary + fallback models, per-session overrides, and 1-click **Reset to Global**. Explicit empty chains (`[]`) are persisted honestly. |
| **Unlimited vs Rate-Limited Mode** | Configured in **Settings → General**. Switching to **Rate-Limited Mode** enables 60-second sliding `RPM`/`TPM` pacing, tighter observation compaction (`8,000`-token threshold), and proactive `429` cooldown rotation. |
| **Per-Model Quotas (`RPM`/`TPM`/`RPD`)** | Configured per model in **Settings → Models**. Enforced even in Unlimited mode: hitting `100% RPD` triggers instant fallback to the next ready model (or a clean daily-quota-exhausted stop without charging failed network preflights). |
| **Proactive Context Compaction** | Inspects the next ready model's configured context window and triggers cache-aware observation compaction when input approaches `> 80%` capacity. |
| **Slot Quick-Metrics & Badges** | Each slot card displays a compact monospace line summarizing bottleneck quota, context usage, and cache hit percentage (showing an honest em-dash `—` when unconfigured), prioritizing `Cooldown Xs` and `Fallback` badges ahead of `Override` and `+N`. |

### Best Practices & Troubleshooting
- **Why is my Decision slot empty?** The **Decision** slot only accepts Decisions-capable endpoints and never silently falls back to a regular chat model. Add a Gemini or OpenRouter Decisions model in **Settings → Models** to activate zero-token arbitration.
- **Why did a slot switch to a fallback model mid-turn?** Check the `Cooldown Xs` badge on the slot card or inspect **Orchestration Deck → Telemetry** to see whether the primary model hit a live provider `429`, local `RPM`/`TPM` ceiling, or `100%` daily `RPD` limit.
- **How do I override a model for just one session?** Change the chain directly inside the Pipeline slot popover. Your global catalog remains untouched, and an `Override` badge reminds you that you can click **Reset to Global** at any time.

---

<p align="left">
  ← <a href="../01-workspace/terminal-diff-and-diagnostics.md">Terminal, Diff & Diagnostics</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="pipeline-and-subagents.md">Pipeline, Roles & Workflows →</a>
</p>

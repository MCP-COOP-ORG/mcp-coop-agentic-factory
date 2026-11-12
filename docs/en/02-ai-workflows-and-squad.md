# 02 · AI Workflows, Cognitive Graph & Resident Squad

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/02-ai-workflows-and-squad.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · **2. AI Workflows & Squad** · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** A single linear ReAct loop pollutes reasoning context with raw build logs, guesses through ambiguous requirements, and executes subtasks serially. **Agentic Factory** introduces **dual engineering modes (`Loop` vs `Graph`)**, **non-generative System One `Decisions API` arbitration (`0` output tokens)**, a **resident 4-subagent squad**, and **100% KV-cache-safe `/` and `@` directives**.

---

## 🧠 Cognitive State-Graph & Squad Fan-Out

```mermaid
flowchart TD
    User["User Prompt + /Slash + @Mentions"] --> THK["[THK] Thinking Node — Context, Architecture & User Dialogue"]

    THK <-->|"consult_decision (Stateless)"| DEC["[DEC] System One Decisions API — 0 Output Tokens"]
    DEC -->|"Low Confidence + Escalation Question"| ShortCircuit["Short-Circuit Escalation → Ask User Immediately"]

    THK -->|"delegate_execution"| EXC["[EXC] Autonomous Coding Sub-Loop — Edit, Write & Verify"]
    EXC -->|"2+ Consecutive Errors"| Foreman["[DEC] Foreman Gate — Continue or Abort & Replan"]
    Foreman -->|"ARCHITECTURAL_BLOCKER"| THK

    THK -->|"delegate_subagent (Parallel withTaskGroup)"| SA1["[SA-1] Explorer — Read-Only Research"]
    THK -->|"delegate_subagent"| SA2["[SA-2] Implementer — Full Coding Loop"]
    THK -->|"delegate_subagent"| SA3["[SA-3] Reviewer — Read-Only + /tmp Test Verification"]
    THK -->|"delegate_subagent"| SA4["[SA-4] Browser — Hardened Split-Horizon WKWebView"]
```

---

## ⚙️ Dual Engineering Modes & System One `Decisions API`

| Capability | How It Works | Architectural Payoff |
| :--- | :--- | :--- |
| **`Loop Engineering` (`.loop`)** | Classical fast ReAct loop routing Step 1 through `[THK]` and Steps `2..N` through `[EXC]`, with optional `consult_decision` and `Foreman` loop protection. | Low-latency single-stream execution for straightforward tasks. |
| **`Graph Engineering` (`.graph`)** | Stateful `[THK] ⇄ [DEC] → [EXC]` state machine maintaining isolated persistent `.thinking` and `.execution` histories per agent. Direct `write_file` and `run_command` are gated out of `[THK]` while `[EXC]` is active. | Keeps `[THK]` crystal-clear for high-level design while `[EXC]` absorbs noisy multi-file edits and compiler output. |
| **System One `Decisions API` (`[DEC]`)** | Stateless calls to Google Gemini (`/v1beta/decisions`) and OpenRouter (`/api/alpha/decisions`) using calibrated `noul`, `choice`, and `score` primitives (`0` output tokens). `[DEC]` never auto-substitutes generative `Default` chat models. | Instant probabilistic arbitration, **Short-Circuit User Escalation** (`0` wasted `[THK]` turns on ambiguous product intent), context-free **Command Safety Classification**, and **Foreman** regression-loop abort. |

---

## 👥 Declarative Resident Subagent Squad (`[MA]` + `[SA-1..4]`)

Defined 100% declaratively inside `SystemHarness/Dataset/` with **zero hardcoded role switches** in Swift:

| Agent | Role & Lifecycle | Allowed Workspace & MCP Scope | Isolation & Memory |
| :--- | :--- | :--- | :--- |
| **`[MA]` Orchestrator** | Pinned session lead (`indentationLevel: 0`) | Full orchestration, `delegate_subagent`, active `Rules` / `Skills` / `Hooks` / `MCP` | Full `<context_graph_index>` & unified user timeline |
| **`[SA-1]` Explorer** | `Sleeping → Working → Standby → Stopped` | `read_file`, `search_codebase`, `query_context`; MCP `read_only` | `filesystemWriteAllowed = false`, scoped `.context/` slice (`depth <= 1`) |
| **`[SA-2]` Implementer** | Parallel or sequential coding specialist | All 6 coding tools (`write_file`, `edit_file`, `run_command`, etc.); MCP `inherited` | Shared session checkout/worktree; edits bind to parent `[MA]` `Undo` checkpoint |
| **`[SA-3]` Reviewer** | Verification & audit specialist | `read_file`, `search_codebase`, `query_context`, `run_command`; MCP `read_only` | Read-only project root at XNU Seatbelt boundary + `/tmp` scratch for test runners |
| **`[SA-4]` Browser** | Untrusted web & local preview agent | `browser_navigate`, `browser_snapshot`, `browser_act`, `browser_screenshot` | `filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`, ephemeral `WKWebView` |

> [!TIP]
> **Warm `Standby` KV Memory:** Subagents keep isolated `events-SA-N.jsonl` histories and hot server KV-cache prefixes across wakeups (`reset_context: false`), appending a compact ~30-token `<subagent_memory_footprint>` block so `[MA]` always knows what files and graph nodes each specialist already holds in memory.

---

## ⌨️ Declarative `/` Slash Workflows & 7-Contour `@`-Mentions

- **Built-in `[SYS]` & AAIF `[SKILL]` Slash Palette (`/`)**:
  - `/plan` — Sticky `Read-Only` audit producing a quarantined `.plan` artifact with a 1-click **Proceed** implementation CTA.
  - `/grill-me` — Sticky `Read-Only` structured interview rendering clickable `<grill_me_question>` option cards (`1` question per turn).
  - `/goal` — Multiplies iteration budgets for end-to-end autonomous implementation, verification, and `.context/` sync.
  - `/compact` — Summarizes history into a `JSONL` checkpoint while preserving visual scrollback above `Context Compacted`.
  - `/learn` — Extracts reusable lessons into `<harness_learn_proposal>` for user-confirmed `Local` or `Global` persistence.
  - `/<skill-slug>` — Exposes active `user-invocable` AAIF `SKILL.md` bundles with `$ARGUMENTS` interpolation.
- **Native 7-Contour `@`-Mentions (`@`)**:
  - Fuzzy search across **`[FILE]` / `[DIR]`**, **`[SYM]`** (Swift AST `#L` slices), **`[CTX]`** (`.context/` nodes), **`[GIT]`** (`@git:diff`, `@git:<sha>`), **`[AGENT]`** (`@explorer`, `@implementer`, `@reviewer`), **`[ART]`**, and **`[MCP]`** resources.
  - Two-way sync between inline `@tokens` and top attachment chips, Smart Progressive Injection (full text + `SHA-256` Read-Cache warmup for small files; structural AST passports for oversized files/directories), and tail `<mentioned_context>` delivery preserving **100% server prefix KV-cache**.

---

<p align="left">
  ← <a href="01-workspace-and-ui.md">01. Workspace & Native UI</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="03-harness-and-mcp.md">03. Harness Wizard & MCP Ecosystem →</a>
</p>

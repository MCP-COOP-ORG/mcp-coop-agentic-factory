# Slash Commands (`/`) & 7-Contour `@`-Mentions

> **Docs:** [Home](../index.md) · **01. Workspace** · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Typing long boilerplate instructions into every chat — *"Don't edit files yet, just ask me clarifying questions"*, *"Read these three files and check my latest git diff"*, or *"Remember this convention for next time"* — slows you down and produces inconsistent results. **MCP COOP** replaces ad-hoc prompting with two native, keyboard-first palettes right inside the composer: **Slash Commands (`/`)** for structured engineering workflows, and **7-Contour `@`-Mentions (`@`)** for pinpoint context injection.

Both palettes open in a snappy, non-activating floating **Liquid Glass** menu anchored directly to your text cursor. Slash commands enforce real runtime guardrails (like sticky **Read-Only** locks during planning and interviews) without breaking your provider's KV-cache. Meanwhile, `@`-mentions let you pull exact files, Swift AST symbol slices, architecture graph nodes, Git diffs, specialist subagents, artifacts, and MCP resources — delivered cleanly at the tail of your prompt so your cached system prefix stays 100% hot.

```mermaid
flowchart LR
    Editor["Prompt Composer Cursor"] -->|"/ trigger"| Slash["Slash Palette\n6 Built-In [SYS] Commands\n+ User-Invocable [SKILL] Playbooks"]
    Editor -->|"@ trigger"| Mention["7-Contour @-Mention Palette\nFILE/DIR · SYM · CTX · GIT · AGENT · ART · MCP"]

    Slash --> Gate["Runtime Workflow Gate\nSticky Read-Only · 3x Goal Budget · Compaction · Learn Proposal"]
    Mention --> Tail["Tail Context Injection + SHA-256 Read Cache\n100% Server KV-Cache Prefix Preserved"]
```

---

## Real-World User Cases

### 1. From Fuzzy Idea to Approved Plan (`/grill-me` → `/plan` → `Proceed`)
1. Type **`/grill-me`** followed by your feature goal (for example, *"/grill-me Add offline draft sync with conflict resolution"*). The composer switches into **Sticky Read-Only** mode so no files can be modified while you align on requirements.
2. Answer one focused question per turn using the clickable option chips in the floating bottom overlay (or type a custom answer).
3. Once every design trade-off is settled, type **`/plan`**. The agent audits the codebase in Read-Only mode and saves a structured `.plan` artifact with a one-click **`Proceed`** button. Click **Proceed** to lift Read-Only mode and begin implementation immediately.

### 2. Precision Refactoring with Multi-Contour `@`-Mentions
1. Start typing your request and press **`@`** to summon the mention palette. Even before you type a query, **priority session items** (recently modified files from **Changes** and fresh session artifacts) float to the top.
2. Type a few letters — word-boundary and `camelCase` fuzzy matching instantly ranks exact files, directories, and Swift symbols (`#L` line slices). Attach `@git:diff` to include your current uncommitted changes, `@ctx` to attach a module's architectural contract, and `@reviewer` to route verification straight to the Reviewer subagent.
3. Inline `@tokens` stay in **two-way sync** with the removable attachment chips above the editor. When you send the prompt, MCP COOP injects the resolved context at the tail of the message and warms its local SHA-256 read cache so the agent never wastes a tool call re-reading those files.

### 3. Long-Session Hygiene (`/goal`, `/compact`) & Team Memory (`/learn`)
1. Kicking off a multi-file implementation that needs autonomous build-test-fix cycles? Start with **`/goal`** — MCP COOP triples the iteration budget (`3×`) so the agent can finish coding, run tests, and verify end-to-end without stopping mid-way.
2. When a session grows long, run **`/compact`** (optionally with a focus instruction like *"/compact preserve database migration decisions and failing test notes"*). MCP COOP summarizes earlier turns into a clean checkpoint while keeping your full visual chat scrollback visible above a **Context Compacted** divider.
3. After solving a tricky setup or correcting a recurring mistake, run **`/learn`**. Review the structured proposal card, pick **Local Project** or **Global Profile**, and save — your new rule or skill is immediately live across the Harness Control Deck and `/` palette.

---

## Complete Reference & Under the Hood

### All 6 Built-In `[SYS]` Slash Commands + Custom `[SKILL]` Commands

| Command | Badge | Lifecycle Mode | Runtime Behavior |
| :--- | :---: | :--- | :--- |
| **`/plan`** | `[SYS]` | Sticky Read-Only | Blocks all mutating tools (`write_file`, `edit_file`, `run_command` writes); audits the workspace and produces a quarantined `.plan` artifact with a 1-click **`Proceed`** execution CTA. |
| **`/grill-me`** | `[SYS]` | Sticky Read-Only | Runs a structured requirements interview in Read-Only mode, rendering **one focused question per turn** with clickable option cards in the non-blocking floating overlay. |
| **`/goal`** | `[SYS]` | One-Shot (`3×` budget) | Multiplies the turn iteration budget by **`3×`** for thorough autonomous implementation, verification, and cleanup. |
| **`/compact`** | `[SYS]` | Kernel Action | Summarizes conversation history into a compacted JSONL checkpoint (accepts an optional focus instruction) while preserving visual scrollback above the `Context Compacted` marker. |
| **`/learn`** | `[SYS]` | One-Shot (Host-Confirmed) | Extracts reusable lessons into a structured proposal card; only the host writes the confirmed Rule or Skill to **Local** or **Global** scope — agents never write to config directories directly. |
| **`/race`** | `[SYS]` | Kernel Action (`2×` APFS CoW) | Launches **2 isolated APFS Copy-on-Write candidates** in parallel (`~/.mcp-coop/sandbox/shadow/<raceID>/<candidateID>`), runs optional verification & `EvalJudgeGrader`, and opens the **Arena Comparison** modal (`Candidate A | Candidate B`, **Apply Winner** / **Discard Both**). Also toggleable via **Race 2x** in the composer control bar (project sessions only). |
| **`/<skill-slug>`** | `[SKILL]` | One-Shot | Dynamically generated for every active AAIF `SKILL.md` package marked `user-invocable: true`, complete with `argument-hint` display and `$ARGUMENTS` interpolation. |

> [!TIP]
> **Inline & Backtick-Safe Invocation:** You can type a slash command at the start of your prompt or inline at any word boundary. Commands wrapped inside `` `backticks` `` (like `` `/plan` `` in a technical question) are ignored so you can talk about commands without triggering them.

### All 7 `@`-Mention Contours

| Contour | Badge | What It Resolves | Example |
| :--- | :---: | :--- | :--- |
| **Files & Directories** | `[FILE]` / `[DIR]` | Workspace source files and directory listings (filtered by `.gitignore` and protected-path security policies). | `@SettingsModalWidget.swift` |
| **Code Symbols** | `[SYM]` | Exact Swift AST symbol slices (`struct`, `class`, `actor`, `enum`, `protocol`, `func`) with 1-based `#L` line anchors. | `@AgentKernel` |
| **Context Graph Nodes** | `[CTX]` | Living architecture nodes (Systems, Modules, Contracts, Workflows, Decision Logs) with token-efficient XML slices. | `@con-telemetry-observatory` |
| **Git Context** | `[GIT]` | Live uncommitted working-tree diff or specific unpushed commit diffs. | `@git:diff`, `@git:<sha>` |
| **Specialist Agents** | `[AGENT]` | Direct routing or focus hints for resident squad specialists. | `@explorer`, `@implementer`, `@reviewer`, `@browser` |
| **Session Artifacts** | `[ART]` | Plans, reports, screenshots, and quarantined downloads from the current session. | `@plan-offline-sync.md` |
| **MCP Resources** | `[MCP]` | Live resources exposed by connected Stdio or Streamable HTTP MCP servers. | `@mcp:linear/issue-42` |

### Ranking & KV-Cache Guarantees

| Mechanism | Specification |
| :--- | :--- |
| **Smart Fuzzy Ranking** | Ranks candidates in deterministic priority order: exact match → word-boundary / `camelCase` match → prefix match → substring match, with an extra boost for priority session items (active Git changes and recent artifacts). |
| **KV-Cache Prefix Stability** | Neither Sticky Read-Only gates nor `@`-mentions mutate your pinned system prompt or wire tool schemas. Directives and resolved context append cleanly at the prompt tail so server prefix caching remains **100% intact**. |
| **Read-Cache Warming** | Files and Context Graph nodes attached via `@`-mentions automatically warm the local SHA-256 read cache for the active branch, preventing redundant tool reads on Turn 1. |
| **Two-Way Chip Sync** | Removing an attachment chip above the composer removes its inline `@token`, and deleting the inline `@token` removes the chip automatically. |

---

## Everyday Prompt Recipes

Combine `/` workflows and `@`-mentions for crisp, repeatable results:

| Goal | Example Prompt |
| :--- | :--- |
| **Clarify a fuzzy feature spec** | `/grill-me Design a background retry queue for @NetworkClient` |
| **Plan a safe refactor** | `/plan Refactor @AuthStore to support token rotation based on @con-auth-boundary` |
| **Review uncommitted work** | `@reviewer Audit @git:diff for concurrency bugs and missing edge-case tests` |
| **Ship end-to-end autonomously** | `/goal Implement the approved plan in @plan-retry-queue.md and verify all tests pass` |
| **Trim a long session** | `/compact Keep architectural decisions and remaining TODOs, drop old build logs` |
| **Capture a team convention** | `/learn Always use structured concurrency instead of detached tasks in this repo` |

> [!NOTE]
> **Custom Skills Appear Automatically:** Any enabled AAIF `SKILL.md` playbook in your Global or Local Harness marked `user-invocable: true` is immediately available in the `/` palette as `/<skill-slug>`, with its `argument-hint` displayed inline and `$ARGUMENTS` automatically substituted.

---

<p align="left">
  ← <a href="conveyor-chat.md">Conveyor Group Chat</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="terminal-diff-and-diagnostics.md">Terminal, Diff & Diagnostics →</a>
</p>

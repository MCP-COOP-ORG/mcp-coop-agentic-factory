# Harness Control Deck

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · **03. Harness & MCP** · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Every serious AI engineering workflow accumulates four distinct kinds of customizations: **Rules** (coding standards and architectural guardrails), **AAIF Skills** (reusable task playbooks), **Lifecycle Hooks** (automated checks before or after tool calls), and **MCP Servers** (external integrations). In most tools, these live scattered across hidden dotfiles, making it impossible to tell which agent has which rules enabled, how many tokens they add to your prompt, or why a hook triggered.

The **Harness Control Deck** (under **Orchestration Deck → Harness**) brings all of your workspace and global agent capabilities into one live, visual **5-ribbon deck**: **Agents**, **Rules**, **Skills**, **Hooks**, and **MCP Servers**. Select any agent in the top ribbon — `[MA]` or any resident subagent — to see and toggle its exact active bindings, inspect token budgets on hover, save custom **Role Defaults** for future sessions, or capture new team lessons safely through the human-confirmed **`/learn`** workflow.

```mermaid
flowchart TD
    subgraph Discovery["Dual-Scope Live Discovery"]
        G["Global Profile\n~/.mcp-coop/ & ~/.agents/"]
        L["Local Workspace (Trust-Gated)\n.agents/ · .claude/ · .mcp.json · AGENTS.md"]
    end

    subgraph Deck["5-Ribbon Harness Control Deck"]
        R1["1. Agents Ribbon ([MA] · [SA-1..4]) — Active Token Budget · Save Default / Reset"]
        R2["2. Rules Ribbon (AGENTS.md · CLAUDE.md · GEMINI.md) — Pin & Drag-and-Drop"]
        R3["3. Skills Ribbon (AAIF SKILL.md Playbooks) — Pin & Drag-and-Drop"]
        R4["4. Hooks Ribbon (Chronological Lifecycle Order)"]
        R5["5. MCP Servers Ribbon (Pinned → Active → Inactive + Add)"]
    end

    Discovery --> Deck
    Deck --> Inherit["Effective State: Session Override → Role Default → Baseline"]
```

> [!TIP]
> **Keep subagents lean:** By default, `[MA]` inherits all discovered Rules, Skills, Hooks, and MCP servers enabled, while subagents (`[SA-1..4]`) start with capabilities toggled **off**. Turn on only what each specialist actually needs and click **Save Default** to keep prompt overhead low and KV-cache hits high.

---

## Real-World User Cases

### 1. Tailoring Rules & Skills per Agent Role (and Saving Role Defaults)
1. Open **Orchestration Deck → Harness**. The top **Agents** ribbon starts on **`[MA]`**, showing its current active harness configuration across the four ribbons below.
2. Click **`[SA-2] Implementer`** in the **Agents** ribbon. Its card expands to reveal its active token budget, MCP disclosure mode (`Eager <= 20` vs `Lazy`), and **Save Default / Reset** actions.
3. Toggle on your repository's coding style rule in the **Rules** ribbon and your testing playbook in the **Skills** ribbon.
4. Click **Save Default** to persist those bindings as `[SA-2]`'s permanent Role Default for all future sessions — or leave it unsaved if you only want the change for your current session.

### 2. Inspecting Token Weights, Pinning Favorites & Opening Source Files
1. Hover over any Rule, Skill, Hook, or MCP card (smooth `200 ms` debounce) to float a coordinate-anchored **metrics preview** showing token weight, heading count, bundled helper scripts and references, hook timeouts, or discovered tool counts.
2. Click the **Pin** toggle on the left rail of your favorite Rules or Skills, or drag cards horizontally by their 6-dot grip handle to keep them at the front of the ribbon. Toggling a Rule or Skill on or off keeps it stationary so cards never jump beneath your pointer.
3. Click any card to open its full **Liquid Glass Inspector Popover**, where you can read its full description, click **Open File** to edit it in your configured external IDE, or click **`@Mention`** to drop it straight into your active prompt.

### 3. Capturing a Reusable Team Rule Safely with Zero-Trust `/learn`
1. You just corrected an agent on a subtle project convention (for example, how your team handles migrations or package resources) and want it remembered automatically.
2. Type **`/learn`** in the prompt composer (optionally adding a short focus hint).
3. Because agents are strictly blocked from writing directly to `.agents/` or `~/.mcp-coop/config/`, the agent emits a structured **Learn Proposal** in the non-blocking bottom overlay.
4. Review the exact proposed Rule or Skill content, pick **Local Workspace** (committed with your repo) or **Global Profile** (shared across all your projects), and confirm. MCP COOP writes the file atomically and refreshes your Harness ribbons and `/` slash palette immediately.

---

## Complete Reference & Under the Hood

### The 5 Ribbons & Deterministic Ordering Policies

| Ribbon | Discovered Sources | Layout, Ordering & Interaction |
| :--- | :--- | :--- |
| **1. Agents** | `[MA]` Orchestrator + resident subagents (`[SA-1..4]`) from built-in system blueprints. | Selecting an agent scopes ribbons 2–5 to that role; active card expands with token budget, MCP disclosure mode, and **Save Default** / **Reset**. |
| **2. Rules (`[RULE]`)** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` across Global and Trust-Gated Local scopes. | **Pinned → Unpinned** with intra-group horizontal Drag & Drop. 3-row cards (title, token metrics, `Local`/`Global` badge + toggle) remain stationary on toggle. |
| **3. Skills (`[SKILL]`)** | Standard AAIF `SKILL.md` packages (`agentskills.io` frontmatter + bundled helper scripts & references). | **Pinned → Unpinned** with intra-group horizontal Drag & Drop. User-invocable skills sync live into the `/` slash palette. |
| **4. Hooks** | Built-in lifecycle gates + `hooks.json` (`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Stop`). | Strictly **chronological lifecycle order** (no Pin or Drag & Drop) so execution sequence is always predictable. |
| **5. MCP Servers** | `mcp_config.json`, `.mcp.json`, and configured connectors. | 3-group ordering: **Pinned → Active → Inactive** with intra-group Drag & Drop, plus leading/trailing **`+ Add`** cards linking straight to **Settings → Connectors**. |

### Per-Agent Inheritance & Persistence Precedence

| Priority | Source | Scope & Persistence |
| :---: | :--- | :--- |
| **1 (Highest)** | **Session Override** | Toggling any Rule, Skill, Hook, or MCP card updates the active session's manifest immediately without mutating other sessions. |
| **2** | **Role Default** | Clicking **Save Default** on an agent card saves its custom harness baseline into `~/.mcp-coop/config/agents.json` for all future sessions. |
| **3 (Baseline)** | **Built-In Default** | `[MA]` starts with discovered capabilities enabled by default; `[SA-1..N]` start default-off until explicitly bound. |

### AAIF Skills, Lifecycle Hooks & Trust Boundaries

| Feature | Specification & Security Guardrails |
| :--- | :--- |
| **AAIF `SKILL.md` Frontmatter** | Supports `user-invocable` (exposes `/<skill-slug>` in the composer), `disable-model-invocation` (manual trigger only), and `argument-hint` (`$ARGUMENTS` interpolation). |
| **Hook Lifecycle Events** | `SessionStart` · `UserPromptSubmit` · `PreToolUse` (can block unsafe tool calls before execution) · `PostToolUse` · `Stop`. |
| **Dual-Contour Hook Execution** | Built-in system hooks always run before external scripts. External `hooks.json` scripts require an explicit **SHA-256 trust digest** before execution and run inside the **macOS Seatbelt** sandbox (fail-closed if modified or untrusted). |
| **Workspace Trust Gate** | Local workspace `.agents/`, `.claude/`, `.mcp.json`, and `hooks.json` entries are isolated behind the project's **Trusted Repository** toggle in **Project Settings**, preventing untrusted repos from auto-executing hooks or local servers. |
| **KV-Cache Canonical Sorting** | Discovered Rules, Skills, and Hooks are deduplicated and sorted canonically before prompt compilation so toggling unrelated UI state never busts your server prefix KV-cache. |

---

<p align="left">
  ← <a href="../02-agents-and-orchestration/live-browser.md">Hardened Live Browser</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="mcp-connectors.md">MCP Connectors →</a>
</p>

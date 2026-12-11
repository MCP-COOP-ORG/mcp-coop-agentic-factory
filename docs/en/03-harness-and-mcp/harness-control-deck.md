# Harness Control Deck

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · **03. Harness & MCP** · [04. Context, Telemetry & Evals](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Every serious AI engineering workflow accumulates four distinct kinds of customizations: **Rules** (coding standards and architectural guardrails), **AAIF Skills** (reusable task playbooks), **Lifecycle Hooks** (automated checks before or after tool calls), and **MCP Servers** (external integrations). In most tools, these live scattered across hidden dotfiles, making it impossible to tell which role has which rules enabled, how many tokens they add to your prompt, or why a hook triggered.

The **Harness Control Deck** (under **Orchestration Deck → Harness**) brings all of your workspace and global agent capabilities into one live, visual **5-ribbon deck**: **Agents**, **Rules**, **Skills**, **Hooks**, and **MCP Servers**. Select any role in the top ribbon — **Coordinator** or any specialist role — to see and toggle its exact active bindings, inspect token budgets on hover, save custom **Role Defaults** for future sessions, or capture new team lessons safely through the human-confirmed **`/learn`** workflow.

```mermaid
flowchart TD
    subgraph Discovery["Dual-Scope Live Discovery"]
        G["Global Profile\n~/.mcp-coop/ & ~/.agents/"]
        L["Local Workspace (Trust-Gated)\n.agents/ · .claude/ · .mcp.json · AGENTS.md"]
    end

    subgraph Deck["5-Ribbon Harness Control Deck"]
        R1["1. Agents Ribbon (Coordinator & Specialist Roles) — Active Token Budget · Save Default / Reset"]
        R2["2. Rules Ribbon (AGENTS.md · CLAUDE.md · GEMINI.md) — Pin & Drag-and-Drop"]
        R3["3. Skills Ribbon (AAIF SKILL.md Playbooks) — Pin & Drag-and-Drop"]
        R4["4. Hooks Ribbon (Chronological Lifecycle Order)"]
        R5["5. MCP Servers Ribbon (Pinned → Active → Inactive + Add)"]
    end

    Discovery --> Deck
    Deck --> Inherit["Effective State: Session Override → Role Default → Baseline"]
```

> [!TIP]
> **Keep specialists lean:** By default, the **Coordinator** inherits all discovered Rules, Skills, Hooks, and MCP servers enabled, while specialist roles start with capabilities toggled **off** unless explicitly bound. Turn on only what each specialist actually needs and click **Save Default** to keep prompt overhead low and KV-cache hits high.

---

## Real-World User Cases

### 1. Tailoring Rules & Skills per Role (and Saving Role Defaults)
1. Open **Orchestration Deck → Harness**. The top **Agents** ribbon starts on **Coordinator**, showing its current active harness configuration across the four ribbons below.
2. Click a specialist role (for example, **Implementer** or **Reviewer**) in the **Agents** ribbon. Its card expands to reveal its active token budget, MCP disclosure mode (`Eager <= 20` vs `Lazy`), and **Save Default / Reset** actions.
3. Toggle on your repository's coding style rule in the **Rules** ribbon and your testing playbook in the **Skills** ribbon.
4. Click **Save Default** to persist those bindings as that role's permanent **Role Default** for all future sessions — or leave it unsaved if you only want the change for your current session.

### 2. Inspecting Token Weights, Pinning Favorites & Opening Source Files
1. Hover over any Rule, Skill, Hook, or MCP card (smooth `200 ms` debounce) to float a coordinate-anchored **metrics preview** showing token weight, heading count, bundled helper scripts and references, hook timeouts, or discovered tool counts.
2. Click the **Pin** toggle on the left rail of your favorite Rules or Skills, or drag cards horizontally by their 6-dot grip handle to keep them at the front of the ribbon. Toggling a Rule or Skill on or off keeps it stationary so cards never jump beneath your pointer.
3. Click any card to open its full **Liquid Glass Inspector Popover**, where you can read its full description, click **Open File** to edit it in your configured external IDE, or click **`@Mention`** to drop it straight into your active prompt.

### 3. Capturing a Reusable Team Rule Safely with Zero-Trust `/learn`
1. You just corrected an agent on a subtle project convention (for example, how your team handles migrations or package resources) and want it remembered automatically.
2. Type **`/learn`** in the prompt composer (optionally adding a short focus hint).
3. Because agents are strictly blocked from writing directly to `.agents/` or `~/.mcp-coop/config/`, the agent emits a structured **Learn Proposal** in the non-blocking bottom overlay.
4. Review the exact proposed Rule or Skill content, pick **Local Workspace** (committed with your repo) or **Global Profile** (shared across all your projects), and confirm. MCP COOP writes the file atomically and refreshes your Harness ribbons and `/` slash palette immediately.

### 4. Closing the Learning Loop with Episodic Memory (`Learned Guardrails`)
1. Whenever `Foreman` aborts a regression loop, `Author ⇄ Verifier` rejects a patch, or you toggle **Save as Lesson** on a row in **Diagnostics → Logs**, MCP COOP proposes a candidate guardrail at zero extra LLM cost.
2. Every candidate passes through `OutputDLPScrubber` (stripping secrets before disk I/O) and deterministic write admission (`<= 280` chars, `SHA-256` deduplication, `64`-lesson project quota, `0o600` `~/.mcp-coop/memory/<project-hash>/lessons.jsonl` — zero files written into your repository), landing strictly in **Pending Review** — never injected until you approve it.
3. In **Harness Control Deck → Learned Guardrails**, click **Approve** to activate a guardrail, **Dismiss** / **Restore** / **Delete** to curate rules, or toggle **Auto-inject** (on by default) to pause or resume injection on demand. Active rules (top-6 prioritized by `ContextSteeringScope` and module overlap) are injected into the tail `contextSupplement` (`<project_learned_guardrails>`) without breaking KV-cache prefix invariance.

---

## Complete Reference & Under the Hood

### The 5 Ribbons & Deterministic Ordering Policies

| Ribbon | Discovered Sources | Layout, Ordering & Interaction |
| :--- | :--- | :--- |
| **1. Agents** | **Coordinator** + specialist roles from the 11-role system catalog. | Selecting a role scopes ribbons 2–5 to that role; active card expands with token budget, MCP disclosure mode, and **Save Default** / **Reset**. |
| **2. Rules (`[RULE]`)** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` across Global and Trust-Gated Local scopes. | **Pinned → Unpinned** with intra-group horizontal Drag & Drop. 3-row cards (title, token metrics, `Local`/`Global` badge + toggle) remain stationary on toggle. |
| **3. Skills (`[SKILL]`)** | Standard AAIF `SKILL.md` packages (`agentskills.io` frontmatter + bundled helper scripts & references). | **Pinned → Unpinned** with intra-group horizontal Drag & Drop. User-invocable skills sync live into the `/` slash palette. |
| **4. Hooks** | Built-in lifecycle gates + `hooks.json` (`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Stop`). | Strictly **chronological lifecycle order** (no Pin or Drag & Drop) so execution sequence is always predictable. |
| **5. MCP Servers** | `mcp_config.json`, `.mcp.json`, and configured connectors. | 3-group ordering: **Pinned → Active → Inactive** with intra-group Drag & Drop, plus leading/trailing **`+ Add`** cards linking straight to **Settings → Connectors**. |

### Per-Role Inheritance & Persistence Precedence

| Priority | Source | Scope & Persistence |
| :---: | :--- | :--- |
| **1 (Highest)** | **Session Override** | Toggling any Rule, Skill, Hook, or MCP card updates the active session's manifest immediately without mutating other sessions. |
| **2** | **Role Default** | Clicking **Save Default** on a role card saves its custom harness baseline into `~/.mcp-coop/config/agents.json` for all future sessions. |
| **3 (Baseline)** | **Built-In Default** | **Coordinator** starts with discovered capabilities enabled by default; specialist roles start default-off until explicitly bound. |

### AAIF Skills, Lifecycle Hooks & Trust Boundaries

| Feature | Specification & Security Guardrails |
| :--- | :--- |
| **AAIF Standard Skills** | Validates `name` (`1–64` chars, lowercase kebab-case) and `description` (`1–1024` chars), scans `scripts/` and `references/`, and filters user-invocable vs model-invocable skills. |
| **Untrusted Repository Gate** | Newly added repositories default to **Untrusted (`isTrusted = false`)**. While untrusted, local `.agents/` rules/skills, `.mcp.json`, and local `hooks.json` are suppressed until you explicitly mark the repository trusted in **Settings → Project Settings**. |
| **SHA-256 Hook Approval** | External hooks execute inside a macOS Seatbelt sandbox **only** after their content `SHA-256` digest is approved. If a hook file changes on disk, it is automatically paused until re-approved. |
| **Zero-Trust `/learn` Gate** | Agents cannot silently overwrite `.agents/` or `~/.mcp-coop/config/`. All learned rules and skills require explicit human confirmation in the floating Learn Proposal overlay. |
| **Episodic Learned Guardrails** | Stored per project in `~/.mcp-coop/memory/<project-hash>/lessons.jsonl` (`0o600`, zero files in the project repo) after `OutputDLPScrubber` redaction and `SHA-256` deduplication (`<= 64` lessons). Only human-approved `.active` lessons inject (top-6, KV-cache-safe tail XML) when **Auto-inject** is enabled. |

---

<p align="left">
  ← <a href="../02-agents-and-orchestration/live-browser.md">Hardened Live Browser</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="mcp-connectors.md">MCP Connectors & OAuth 2.1 →</a>
</p>

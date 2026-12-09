# Pipeline Mission Control, Roles & Workflows

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · **02. Agents** · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context, Telemetry & Evals](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Complex software tasks rarely fit one generalist agent. Exploring an unfamiliar codebase, diagnosing a tricky race condition, implementing changes across modules, auditing security, and checking a live web preview all require different tools and different safety boundaries. Asking one monolithic agent to do everything serially is both slow and risky — a browser agent reading external pages should never hold write access to your repository, and two parallel coding agents should never overwrite the same file at once.

**Pipeline Mission Control** (under **Orchestration Deck → Pipeline**) gives you a real-time command center for the **Coordinator** and its **Live Hired-Agent Hierarchy Tree**. Instead of static placeholder slots, the Coordinator hires only the specialists a task actually needs from a curated **11-role catalog**, runs them through **7 deterministic phase-gated workflows**, and passes structured **Pass-by-Pointer `#H-N` Handoffs** between them. You can monitor the live parent → child tree, click any `#H-N` handoff badge to inspect exactly what one specialist handed to the next, stop or **Dismiss** any branch cleanly, and control how deeply agents may delegate per project.

```mermaid
flowchart TD
    subgraph Tier1["Tier 1 · Coordinator"]
        COORD["Coordinator (Session Lead)\nActivity Ring · Loop/Graph Toggle · Live Harness Chips · Cascade Stop"]
    end

    subgraph Tier2["Tier 2 · Live Hired-Agent Tree (11-Role Catalog · 7 Phase-Gated Workflows)"]
        EXP["Explorer / Architect\nDiscovery & Planning (Read-Only)"]
        IMP["Implementer / Docs / Debugger\nScoped Edits & Root-Cause Fixes"]
        REV["Reviewer / Security / Perf / QA\nVerification & Audits (Read-Only)"]
        BRW["Browser\nIsolated Web & Preview"]
    end

    subgraph Tier3["Tier 3 · Cognitive Model Slots"]
        SLOTS["Thinking · Decision · Execution\nQuick-Metrics · Fallback Chains · Cooldown Badges"]
    end

    COORD -->|"#H-1 Brief"| EXP & IMP & REV & BRW
    EXP -.->|"#H-2 Handoff"| IMP
    IMP <-->|"Author ⇄ Verifier"| REV
    Tier2 --- SLOTS
```

> [!NOTE]
> **Clean Empty-Squad View:** When you are having a straightforward conversation that doesn't require specialists, Tier 2 stays clean and empty instead of cluttering your screen with idle placeholder cards. Specialists appear live as soon as the Coordinator hires them.

---

## Real-World User Cases

### 1. Watching a Multi-Specialist Workflow & Inspecting `#H-N` Handoffs
1. Ask the **Coordinator** in Chat to investigate a bug, implement the fix, and verify the test suite.
2. Switch the center stage to **Orchestration Deck → Pipeline**. The top **Coordinator** card displays a live activity ring with the exact count of working specialists, while the four summary chips (**Skills**, **Rules**, **Hooks**, **MCP**) highlight whenever a hook or MCP tool fires.
3. In the center tree, watch hired specialists appear dynamically (for example, `explorer-1` → `implementer-1` → `reviewer-1`), each moving through its structured workflow phases.
4. Click any **`#H-N`** handoff badge on a specialist card to open its **Handoff Popover** — showing the structured summary, touched files, verification results, and pointers passed forward without bloating the parent conversation with raw tool dumps.
5. Click any agent node itself to inspect its delegated brief, role boundaries, touched files, and compact warm memory footprint.

### 2. Controlling Delegation Depth per Project
1. By default, each project allows **Max Delegation Depth = `1`** (the **Coordinator** can hire specialists in parallel, while hired specialists focus strictly on their own task without spawning sub-trees).
2. For large multi-module repositories where a lead specialist (such as `architect` or `implementer`) benefits from delegating focused sub-tasks to another specialist, open **`⌘,` → Project Settings** and raise **Max Delegation Depth** for that specific repository.
3. Every child agent respects its parent's boundaries and automatically stops if you trigger a cascade **Stop** or **Dismiss** on any ancestor.

### 3. Surgical Stop, Sleep, or Subtree Dismiss
1. Notice a specialist spending too long scanning an irrelevant directory? Hover over its node and click **Stop** to cancel just that agent cooperatively while the Coordinator and sibling specialists keep working.
2. Finished with a standby specialist (or an entire delegated branch)? Click **Dismiss** to cleanly retire that agent and its descendant subtree without interrupting the rest of your session.
3. Need to halt an entire multi-agent run immediately? Click the contextual **Stop** button on the top **Coordinator** card to trigger a **cascade stop** that cancels the Coordinator, every active descendant, and any pending modal escalations in one action.

---

## Complete Reference & Under the Hood

### Fixed 3-Tier Pipeline Mission Control Layout

| Tier | Component | Key Controls & Telemetry |
| :--- | :--- | :--- |
| **Tier 1 (Top)** | **Coordinator Card** | Full-width session lead card featuring a live activity ring (active specialist count), live `Loop / Graph` switcher, contextual cascade `Stop` button, and 4 interactive harness summary chips (`Skills`, `Rules`, `Hooks`, `MCP`) with `Local` / `Global` badges. |
| **Tier 2 (Center)** | **Live Hired-Agent Tree** | Independently scrollable `parent → children` hierarchy tree showing only active/hired specialists (zero ghost stubs), `#H-N` handoff inspection popovers, session-scoped Pin & Drag-and-Drop ordering, hover `Stop` / `Dismiss` controls, and role inspector popovers. |
| **Tier 3 (Bottom)** | **Cognitive Model Slots Row** | Fixed horizontal row for **Thinking**, **Decision**, and **Execution** with SF Symbol circle badges, monospace quick-metrics, `Cooldown` / `Fallback` / `Override` badges, and chain editor popovers. |

### The 11-Role Specialist Catalog

MCP COOP ships with **11 built-in roles** organized as a clean inheritance hierarchy (**Coordinator** + **7 base specialist roles** + **3 specialized subclasses**):

| Role | Inherits From | Access & Purpose |
| :--- | :---: | :--- |
| **Coordinator** | — | Session lead: talks to you, plans work, hires specialists, and synthesizes results. |
| **Explorer** | Base | Read-only codebase research, architecture mapping, and Context Graph exploration. |
| **Architect** | Base | Read-only technical design, interface contracts, and migration planning. |
| **Implementer** | Base | Scoped code edits, refactors, and builds bound to parent turn `Undo` checkpoints. |
| **Debugger** | Base | Root-cause investigation, minimal reproduction, targeted fix, and regression verification. |
| **Reviewer** | Base | Read-only code review, verification commands, and quality audits (Seatbelt read-only root). |
| **QA** | Base | Test planning, verification execution, and edge-case validation. |
| **Browser** | Base | Ephemeral sandboxed web research & local dev preview (`0` file writes, `0` shell, `0` MCP). |
| **Docs** | `Implementer` | Documentation authoring and EN/RU synchronization scoped to docs/README paths. |
| **Security** | `Reviewer` | Read-only security audit, OWASP checks, and boundary verification. |
| **Perf** | `Reviewer` | Read-only performance profiling, allocation checks, and bottleneck analysis. |

### The 7 Deterministic Phase-Gated Workflows

When the Coordinator delegates a task, the hired specialist executes inside one of **7 deterministic workflows** (`wf.discovery`, `wf.plan`, `wf.implement`, `wf.debug`, `wf.review`, `wf.qa`, `wf.browser`):
- **Input Validation (`0` LLM tokens):** Invalid delegation payloads are rejected before a specialist is even spawned.
- **Phase-Scoped Tools:** Each phase unlocks only the tools appropriate for that stage (for example, read-only investigation before editing, then verification before finishing) and transitions cleanly via structured phase handoffs.
- **Structured `#H-N` Handoffs:** Specialists finish by publishing a validated `#H-N` handoff envelope on the session blackboard (with automatic self-correction if a required field is missing). Downstream agents receive `#H-N` by pointer instead of re-sending giant transcripts.

### Built-In Multi-Agent Safety Gates

| Safety Gate | How It Protects Your Workspace |
| :--- | :--- |
| **Disjoint File Ownership** | Prevents two parallel coding specialists from editing overlapping file paths at the same time. |
| **Parallel Build Gate** | Blocks concurrent competing builds when `2+` coding specialists are active simultaneously so build artifacts don't collide. |
| **Author ⇄ Verifier Loop** | Automatically pairs an implementing specialist with a read-only verifier for up to `2` verification rounds when needed. |
| **Native Stall Watchdog** | Detects timeouts and provider `429` / `503` stalls automatically using zero LLM tokens. |
| **Shared Atomic Undo** | Every file change made by hired coding specialists binds to the parent turn checkpoint — clicking **Undo** in Chat reverts specialist edits cleanly too. |

---

<p align="left">
  ← <a href="cognitive-engine-loop-vs-graph.md">Cognitive Engine: Loop vs Graph</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="live-browser.md">Hardened Live Browser →</a>
</p>

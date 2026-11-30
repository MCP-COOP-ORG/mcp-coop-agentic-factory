# Pipeline Mission Control & Subagent Squad

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · **02. Agents** · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Complex software tasks rarely fit one specialist. Researching an unfamiliar module, editing production code, running an independent verification pass, and checking a live web preview all require different tools and different safety boundaries. Asking one monolithic agent to do everything serially is both slow and risky — a browser agent checking external docs should never hold write access to your repository, and a code explorer shouldn't accidentally modify files while mapping dependencies.

**Pipeline Mission Control** (under **Orchestration Deck → Pipeline**) gives you a real-time command center for the **Main Orchestrator (`[MA]`)** and its **Resident Subagent Squad (`[SA-1..4]`)**. When `[MA]` receives a multi-part goal, it delegates independent subtasks in parallel across specialized subagents — each enforcing strict tool, filesystem, and MCP policies. You can monitor live activity rings, inspect any subagent's current brief and touched files, pin or reorder cards per session, and stop either a single runaway subagent or the entire active cascade in one click.

```mermaid
flowchart TD
    subgraph Tier1["Tier 1 · Main Orchestrator ([MA])"]
        MA["[MA] Session Lead\nActivity Ring · Loop/Graph Toggle · Live Harness Chips · Cascade Stop"]
    end

    subgraph Tier2["Tier 2 · Scrollable Subagent Grid (Pin & Drag-and-Drop)"]
        SA1["[SA-1] Explorer\nRead-Only Research"]
        SA2["[SA-2] Implementer\nCode & Edits"]
        SA3["[SA-3] Reviewer\nTests & Verification"]
        SA4["[SA-4] Browser\nSandboxed Web & Preview"]
    end

    subgraph Tier3["Tier 3 · Cognitive Model Slots"]
        SLOTS["[THK] Thinking · [DEC] Decisions · [EXC] Execution\nQuick-Metrics · Fallback Chains · Cooldown Badges"]
    end

    MA --> SA1 & SA2 & SA3 & SA4
    SA1 & SA2 & SA3 & SA4 --- SLOTS
```

> [!NOTE]
> **Operational Console vs Conversation:** Pipeline Mission Control is strictly an operational monitoring and routing console. You never have to hunt through separate subagent chat tabs — all user-facing replies, progress pills, and undo checkpoints stay unified in the main **Conveyor Chat** timeline.

---

## Real-World User Cases

### 1. Watching Parallel Delegation & Inspecting a Specialist Mid-Run
1. Ask `[MA]` in Chat to investigate a performance regression, implement a fix, and verify the test suite.
2. Switch the center stage to **Orchestration Deck → Pipeline**. The top `[MA]` card displays a live activity ring with the exact count of currently working subagents, while the four summary chips (**Skills**, **Rules**, **Hooks**, **MCP**) highlight dynamically whenever a hook or MCP tool fires.
3. Click any of the four harness chips on the `[MA]` card to open a compact popover listing active items with **`Local`** / **`Global`** scope badges and source paths.
4. In the center grid, watch `[SA-1] Explorer` transition from **Sleeping** to **Working**, followed by `[SA-2] Implementer` and `[SA-3] Reviewer`.
5. Click any subagent card to open its **Inspector Popover**, revealing:
   - The exact delegated brief from `[MA]`,
   - Files and context nodes touched during the session,
   - Declarative permission boundaries (filesystem write access, MCP policy, Context Graph slice),
   - Its compact **warm memory footprint**.

### 2. Organizing Your Subagent Grid with Session-Scoped Pin & Drag-and-Drop
1. Working on a frontend-heavy session where you care most about `[SA-2] Implementer` and `[SA-4] Browser`? Click the **Pin** toggle on the left rail of those two cards so they always stay anchored at the front of the grid.
2. Grab the 6-dot grip handle on any card's left rail to drag and reorder it within its group (**Pinned** cards always precede **Unpinned** cards; dragging reorders strictly within each group).
3. Your custom ordering persists automatically for the active session without altering other sessions or global defaults.

### 3. Surgical Single-Subagent Stop vs Instant Cascade Stop
1. Notice `[SA-1] Explorer` spending too long scanning an irrelevant directory? Hover over its card — a zero-jump **Stop** button appears (visible only while the subagent is **Working**). Clicking it cancels only `[SA-1]` cooperatively while letting `[SA-2]` and `[MA]` keep running.
2. When a subagent finishes a task, it enters warm **Standby** rather than losing its memory. If you want to put a Standby or Stopped specialist back to sleep cleanly, hover its card and click **Sleep**.
3. Need to halt an entire multi-agent run immediately? Click the contextual **Stop** button on the top `[MA]` card (visible only while active) to trigger a **cascade stop** that cancels `[MA]`, every running subagent, and any pending modal escalations in one action.

---

## Complete Reference & Under the Hood

### Fixed 3-Tier Pipeline Mission Control Layout

| Tier | Component | Key Controls & Telemetry |
| :--- | :--- | :--- |
| **Tier 1 (Top)** | **`[MA]` Main Orchestrator Card** | Fixed full-width card featuring a live activity ring (active subagent count), live `Loop / Graph` switcher, contextual cascade `Stop` button, and 4 interactive harness summary chips (`Skills`, `Rules`, `Hooks`, `MCP`). |
| **Tier 2 (Center)** | **Scrollable Subagent Grid** | Independently scrollable 4-column grid (scales smoothly up to ~40 subagents with edge scroll fade), deterministic `Pinned` → `Unpinned` ordering, intra-group Drag & Drop persisted per session, zero-jump hover `Stop` (`.working`) / `Sleep` (`.standby`/`.stopped`), and click-triggered Inspector Popover. |
| **Tier 3 (Bottom)** | **Cognitive Model Slots Row** | Fixed horizontal row for `[THK]`, `[DEC]`, and `[EXC]` highlighting live execution across `[MA]` and subagents, monospace quick-metrics, `Cooldown` / `Fallback` / `Override` badges, and chain editor popovers. |

### Resident Subagent Roles & Security Boundaries

| Agent | Lifecycle States | Allowed Tools & MCP Policy | Isolation & Workspace Scope |
| :--- | :--- | :--- | :--- |
| **`[MA]` Orchestrator** | Pinned session lead | Full orchestration, parallel `delegate_subagent`, active Rules/Skills/Hooks/MCP | Full Context Graph index and unified user chat timeline. |
| **`[SA-1]` Explorer** | `Sleeping → Working → Standby → Stopped` | Read-only file, codebase search, and Context Graph queries; **read-only MCP** | Filesystem writes hard-disabled; scoped Context Graph slice (`depth <= 1`). |
| **`[SA-2]` Implementer** | `Sleeping → Working → Standby → Stopped` | Full coding suite (read, write, edit, search, context, shell commands); **inherited MCP** | Operates in active session checkout/worktree; edits bind to parent `[MA]` `Undo` checkpoints. |
| **`[SA-3]` Reviewer** | `Sleeping → Working → Standby → Stopped` | Read, search, context, and verification commands; **read-only MCP** | Project root mounted read-only at the macOS Seatbelt boundary + `/tmp` scratch for test runners. |
| **`[SA-4]` Browser** | `Sleeping → Working → Standby → Stopped` | `browser_navigate`, `browser_snapshot`, `browser_act`, `browser_screenshot` only | Zero filesystem writes, zero shell access, `mcpAccessPolicy = "none"`, ephemeral sandboxed browser. |

### Warm Standby Memory & Concurrency Guarantees

| Guarantee | How It Works |
| :--- | :--- |
| **Structured Parallel Fan-Out** | `[MA]` dispatches independent subagent batches concurrently, waiting cleanly for all branches to finish or cancel. |
| **Zero Recursive Delegation** | Subagents are strictly prevented from spawning child subagents — keeping execution topology flat, predictable, and bounded. |
| **Warm Standby KV-Cache** | Subagents retain isolated per-agent JSONL event histories and hot server KV-cache prefixes across wakeups instead of wiping context after every call. |
| **~30-Token Memory Footprint** | After each subagent finishes, a compact 3-line memory footprint (~30 tokens) reports back to `[MA]` listing which files and Context Graph nodes that specialist already holds in warm memory — avoiding duplicate work on follow-up delegations. |
| **Atomic Undo Binding** | All file mutations performed by `[SA-2] Implementer` bind to the parent `[MA]` turn checkpoint, so clicking **Undo to this point** in Chat cleanly reverts subagent edits as well. |

---

<p align="left">
  ← <a href="cognitive-engine-loop-vs-graph.md">Cognitive Engine: Loop vs Graph</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="live-browser.md">Hardened Live Browser →</a>
</p>

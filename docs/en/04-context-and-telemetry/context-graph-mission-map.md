# Context Graph Mission Map

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · **04. Context & Telemetry** · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

When AI coding agents explore an unfamiliar repository using blind `grep` and directory listing loops, three things break down quickly: they burn thousands of input tokens reading irrelevant files, they miss architectural invariants documented in distant folders, and they lose track of how modules depend on one another. **MCP COOP's Context Graph Mission Map** turns your repository's architecture into a living, interactive visual map — giving both you and your agents a structured, progressive way to navigate code without dumping entire repositories into Turn 1.

Unlike static Markdown wikis that silently drift out of sync with your codebase, MCP COOP continuously scans your project's knowledge graph alongside its real source files, validating structure, file ownership, symbol references, and cross-document relations across **12 integrity contours**. You can visually explore systems, modules, contracts, workflows, and decision logs on a fluid native macOS 26 canvas, watch **Live Radar** pulses light up the exact nodes an agent is querying in real time, and jump straight into Obsidian or `@`-mention any node into your prompt with a single click.

```mermaid
flowchart LR
    S0["Stage 0 · Turn-0 Map\nCompact XML Index + Shallow Hierarchy"]
    S1["Stage 1 · On-Demand Graph Slice\nquery_context(node, depth, include_ast)"]
    S2["Stage 2 · Targeted Source Read\nExact #L Symbol Ranges & Contracts"]
    Map["Context Graph Mission Map\n3 Lenses · Depth Filter · Live Radar · Obsidian Bridge"]

    S0 --> S1 --> S2
    S1 -.->|"Ephemeral live pulses"| Map
```

> [!TIP]
> **Why Progressive Retrieval Beats Blind Search:** On Turn 1, an agent only sees a compact architectural outline (Stage 0). When it needs implementation details, a single `query_context` call (Stage 1) returns the module's boundaries, contracts, test targets, and exact Swift `#L` line anchors — so the agent reads only the exact lines it needs (Stage 2) instead of scanning dozens of files.

---

## Real-World User Cases

### 1. Exploring an Unfamiliar Codebase with Lenses & Depth Dimming
1. Open **Orchestration Deck → Context** to launch the interactive **Context Graph Mission Map**. By default, the depth selector starts at **Depth `1`** (top-level Systems and primary Modules) so even large multi-module repositories stay calm and readable rather than turning into an unreadable hairball.
2. Click **`1`**, **`2`**, **`3`**, **`4`**, or the **`All`** graph icon in the footer bar to progressively reveal deeper layers. Nodes outside your active depth smoothly dim and hide their labels (becoming non-interactive so they never get in the way), while active nodes remain crisp at full opacity.
3. Switch between the **3 informational lenses** in the footer bar to answer different engineering questions:
   - **Architecture:** Sizes nodes strictly by hierarchy depth (`System > Module > Leaf`, independent of connection count) so structural layers and ownership boundaries stand out immediately.
   - **Tokens:** Highlights Turn-0 vs Total token weights (`treeDepth <= 2` rings) so you can spot heavy documentation or oversized modules before they inflate your prompts.
   - **Health & Live:** Surfaces validation halos, untracked-file warnings, real-time agent access pulses, and live **Blast-Radius badges** (active subagents currently operating on a node and `#H-N` handoff touch counts).
4. Hover over any node (`~200 ms` debounce) to preview its metrics inside a macOS 26 **Liquid Glass** hover card with a centered Bezier tail.
5. Click a node to anchor its native **Node Passport** popover. From the Passport you can:
   - Read the full node summary and ownership details.
   - Inspect file-grouped Swift AST symbol anchors (`#L` line numbers).
   - Click any related node to trigger a smooth animated **Fly-to-Node** camera pan across the canvas.
   - Click **Pin** to lock a node's coordinates, **Local Focus** to isolate its immediate neighborhood, **Open in Obsidian**, **`@Mention`** to drop the node directly into your prompt composer, or set its **Visual Steering** mode (`Default` / `Write` / `Read` / `Freeze`) for the active session.

### 4. Visual Steering & Live Blast-Radius Control (Pre-Action Boundaries)
1. Before sending a complex task, click any module or system node on the **Context Graph Mission Map** and pick its **Steering** mode inside the **Node Passport**:
   - **Write (`allowWrite`):** Pins the node's source and test files as the writable boundary for the turn (green semantic ring on canvas).
   - **Read (`readOnly`):** Allows reading and `query_context` inspection while deterministically blocking file writes/edits (accent ring).
   - **Freeze (`frozen`):** Strictly blocks reads, writes, edits, and `query_context` lookups for that node (warning/error ring).
   - **Default:** Clears any explicit steering override on that node.
2. Whenever at least one node is steered in the current session, a compact **Steering Scope chip bar** appears directly above the **Prompt Composer** with a 1-click **Clear** button. Steering scopes are strictly isolated per session (`S1` vs `S2`) and cleared automatically on session reset/delete.
3. On turn submission, MCP COOP injects a compact `<mission_steering_scope>` XML block into the **tail context** (preserving your 5-minute server **KV-prefix cache**) and enforces the boundaries deterministically across `read_file`, `write_file`, `edit_file`, `query_context`, and all delegated subagents (children inherit parent restrictions and can never widen them). Priority is always deterministic: `Freeze > Read > Write`.

### 2. Watching Agents Navigate Live & Catching Architectural Drift
1. Start a multi-file implementation or refactoring task in Chat while keeping **Orchestration Deck → Context** open (or switch to it while the agent is working).
2. Every time the **Coordinator** or a hired specialist (**Explorer**, **Implementer**, **Reviewer**, etc.) calls `query_context`, **Live Radar** emits ephemeral visual pulses across the queried node and its traversed edges — incrementing the session hit counter in memory with **zero JSONL disk writes**.
3. Whenever files change, get reverted, roll back via `Undo`, or when you promote a Scratch session into a Project, MCP COOP runs a debounced background rescan of your graph automatically.
4. If a source file was renamed, a referenced symbol disappeared, or a contract link broke, the **Issues** toggle in the footer bar highlights in warning/error tone. Click it to filter straight to the affected nodes and resolve architectural drift before opening a Pull Request.

### 3. Curating Your Knowledge Graph in Obsidian & A/B Testing Token Impact
1. Click **Open in Obsidian** inside any Node Passport to open the exact Markdown node in Obsidian. If your repository already uses Obsidian, MCP COOP synchronizes `.obsidian/graph.json` node colors and filters automatically — and never creates an unwanted `.obsidian/` folder in repositories that don't use it.
2. Want to benchmark how much your Context Graph actually saves on your own workflows? Open **Settings → General → Context Graph Mode**, toggle between **Enabled** and **Disabled**, and compare Turn-1 prompt sizes and cache hit rates in the [Telemetry Observatory](caching-quotas-and-telemetry.md).

---

## Complete Reference & Under the Hood

### Three-Stage Progressive Retrieval Pipeline

| Stage | Trigger | What the Agent Receives | Token & Latency Payoff |
| :--- | :--- | :--- | :--- |
| **Stage 0 · Turn-0 Map** | Session start | Compact XML `<context_graph_index>` containing top-level hierarchy (`treeDepth <= 2`) and concise summaries. | Eliminates dumping thousands of lines of Markdown or raw directory trees on Turn 1. |
| **Stage 1 · Graph Slice** | `query_context(node_id, depth, include_ast)` | Scoped `<module_boundary>`, owned contracts, test targets, and up to **60** propagated AST symbols with 1-based `#L` anchors. | Replaces 10+ blind `grep` calls with a single structured architectural lookup. |
| **Stage 2 · Targeted Read** | `read_file` / `@`-mention | Only the specific source files or symbol line ranges required, deduplicated by the local SHA-256 read cache. | Minimizes uncached input tokens and preserves hot server KV-cache prefixes. |

### Mission Map Controls & Navigation

| Control Area | Controls & Behavior |
| :--- | :--- |
| **Floating Camera Capsule** | Bottom-right mini-bar with **Zoom Out (`-`)**, **Fit**, and **Zoom In (`+`)**. Camera transitions animate smoothly, and trackpad/scroll-wheel pan & zoom stay strictly scoped to the visible canvas bounds. |
| **Footer Control Bar** | **Lens** picker (`Architecture`, `Tokens`, `Health & Live`), **Filter** popover (with active-filter dot indicator), 1-click **Issues** toggle, **Depth** selector (`All` + `1 2 3 4`; defaults to `1`), and unified **Reset & Refresh** (resets lens, filters, focus, pins, selection, and camera). |
| **Node Interactions** | Drag any node to reposition and pin it; hover (`~200 ms`) for Liquid Glass preview; click for full **Node Passport** (`Summary`, AST `#L` anchors, `Fly-to-Node` links, **Visual Steering** `Default`/`Write`/`Read`/`Freeze`, `Pin`, `Local Focus`, `Open in Obsidian`, `@Mention`). Steered nodes render semantic rings, and `Health & Live` shows active agent & `#H-N` handoff badges. Titles cleanly truncate at `24` characters on canvas. |
| **Physics Engine** | Zero-dependency force-directed layout (Barnes-Hut repulsion, Tier A/B edge springs, radius-aware collision, radial depth forces) that halts automatically once settled for **0% idle CPU**. |

### Graph Discovery, AST Scanner & 12-Contour Validation

| Subsystem | Technical Details |
| :--- | :--- |
| **Multi-Root Discovery** | Automatically detects knowledge graphs under `.context`, `.mcp-coop/context`, `.agents/context`, `docs/context`, or `context`. |
| **Sub-15ms Swift AST Scanner** | Zero-dependency single-pass lexical scanner extracting `struct`, `class`, `actor`, `enum`, `protocol`, `extension`, and `func` declarations, conformances, imports, and 1-based `#L` line anchors without invoking `SwiftSyntax`. |
| **Tech-Stack Detection** | Reads manifests (`Package.resolved` v1/v2/v3, `package.json`, and bundled stack signatures) with noise filtering to identify languages, frameworks, and dependencies automatically. |
| **12-Contour Self-Validator** | Continuously checks YAML schema validity, `CONTAINS` hierarchy depth, single-owner file mapping, ghost symbols, broken relations, untracked source files, canonical sections, cross-document links, contract coverage, and index drift. |

> [!NOTE]
> **Specialist Context Scoping:** When the **Coordinator** delegates a task to a specialist such as **Explorer**, MCP COOP passes a scoped Context Graph slice so specialists stay focused on their assigned module boundary without paying full-repository token overhead.

---

<p align="left">
  ← <a href="../03-harness-and-mcp/mcp-connectors.md">MCP Connectors</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="caching-quotas-and-telemetry.md">Caching, Quotas & Telemetry →</a>
</p>

# Integrated Terminal, Diff Viewer & Trailing Diagnostics

> **Docs:** [Home](../index.md) · **01. Workspace** · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Supervising autonomous agents requires instant visibility into three things: **what files changed**, **what happened under the hood**, and **a real shell** when you want to run a quick command yourself. Switching back and forth to external terminals and Git clients breaks focus — especially when each session may be running on a different Git worktree or copy-on-write snapshot.

**MCP COOP** builds all three directly into the workbench. Press **`⌘J`** at any moment to flip the bottom dock into a full interactive login terminal synced to your active session's checkout. On the right, the **Trailing Sidebar** unites **Logs**, **Changes**, and **Artifacts** with one consistent chromeless filter rhythm, mandatory confirmation popovers before any destructive action, and a centered **Multi-File Unified Diff Viewer** for fast, syntax-highlighted code review.

```mermaid
flowchart LR
    Bottom["Bottom Dock (⌘J Toggle)\nPrompt Composer ⇄ Pooled PTY Terminal ($SHELL -l)"]
    Changes["Trailing · Changes\nFlat A/M/D List · Commit · Unpushed Push"]
    Diff["Multi-File Diff Viewer\nSyntax-Highlighted Unified Diffs · Intent Context & Reject → Author"]
    Logs["Trailing · Logs\n5-Kind Filter · 4 Sort Orders · Actor Filter"]
    Art["Trailing · Artifacts\n0o600 Quarantine · Category & Actor Filters"]

    Bottom --- Changes --> Diff
    Changes --- Logs --- Art
```

---

## Real-World User Cases

### 1. Dropping Into a Session-Synced Terminal (`⌘J`)
1. Select the branch or isolation mode you want from the **Workspace Checkout** pill in the composer bar: **Standard** (direct repo), **Git Branch / Worktree** (isolated parallel branch), or **APFS Shadow Copy-on-Write** (instant macOS clone).
2. Press **`⌘J`** to flip the bottom dock from the Prompt Composer into your live **PTY Terminal** (`$SHELL -l`), already `cd`'d into the exact checkout or worktree of the current session.
3. Run tests, inspect git status, or tail a dev server with full 16-color ANSI palette adaptation matching your Light or Warm Graphite theme. Each session keeps its own pooled terminal alive in memory when you switch chats — use the terminal control bar to **Clear Buffer**, **Restart PTY**, or **Open in External Terminal** whenever you need a dedicated window.

### 2. Reviewing Changes, Inspecting Diffs & Pushing Commits
1. Open the right sidebar's **Changes** tab to see every uncommitted file in a flat, scannable list with colored **`A` (Added)**, **`M` (Modified)**, and **`D` (Deleted)** badges, orange-highlighted file extensions, and `+N / -M` line deltas. Hover any row to see its full relative path.
2. Click any file to open the centered **Multi-File Diff Viewer**. Navigate across all modified files from the pinned left sidebar, inspect syntax-highlighted multi-hunk diffs in the right pane, expand hidden context lines, or click **Open in External IDE** (*Xcode, Cursor, VS Code, Windsurf, Zed,* or *Antigravity* configured in Settings).
3. Need architectural context or a fast correction loop? Click the compact **Context** pill in the file header (or in the **Shadow Dry-Run** review modal) to open an on-demand popover listing which **`#H-N` handoffs** and specialist roles modified the file, affected **`.context/` modules and contracts**, and any **untracked** paths. Click **Reject & Explain** to send structured feedback (file path, `#H-N` tag, affected modules, and your comment) straight into the active session's Prompt Composer without leaving your review flow.
4. Need to undo a bad edit? Click the per-file **Revert** icon (or **Revert All** in the header) and confirm in the safety popover. When everything looks right, click the green **Commit** button in the `Uncommitted (N)` header to stage and commit, then click the yellow **Push** button in the bottom-pinned `Unpushed Commits (N)` panel to push upstream.

### 3. Auditing Activity, Security Events & Quarantined Artifacts
1. Switch the right sidebar to **Logs** to inspect a unified live feed combining agent activity (`info`, `success`, `warning`, `error`) and Zero-Trust **security audit events** (`security`).
2. Click the 5 chromeless quick-filter icons on the left to isolate specific levels, filter by actor (**Coordinator** or any hired specialist), or switch sort order (**Newest**, **Oldest**, **Severity**, **Actor**). You can also flag any log incident directly into your local **Eval Cases** catalog. Click **Clear Logs** to reset your current view — MCP COOP records a visual clear timestamp without ever mutating or erasing the underlying append-only audit files on disk.
3. Open **Artifacts** to browse plans, reports, browser screenshots, and downloads held in `0o600` quarantine. Filter by category or producing agent, preview contents safely inside the app, or delete unwanted artifacts through a confirmation popover.

---

## Complete Reference & Under the Hood

### Integrated PTY Terminal (`⌘J`)

| Feature | Specification |
| :--- | :--- |
| **Per-Session PTY Pool** | Maintains live `$SHELL -l` terminal sessions keyed by session ID; switching chats preserves running shells without killing processes. |
| **Checkout & Theme Sync** | Automatically launches inside the active session's project folder, Git worktree, or APFS CoW checkout and updates its 16-color ANSI palette live when switching Light / Warm Graphite themes. |
| **Control Bar Actions** | Live session status indicator, **Clear Buffer**, **Restart PTY**, and **Open in External Terminal**. |
| **Clean Teardown** | Deleting a session or quitting MCP COOP (`⌘Q`) cleanly terminates pooled PTY processes with zero orphan shells. |

### Trailing Sidebar: Logs, Changes & Artifacts

| Tab | Quick Filters & Sorting | Actions & Safety Guarantees |
| :--- | :--- | :--- |
| **Logs** | **5-kind icon bar:** `Success`, `Info`, `Warning`, `Error`, `Security` · **4 sort orders:** `Newest`, `Oldest`, `Severity`, `Actor` · **Actor picker** (`Coordinator` and hired specialists). | Progressive disclosure rows, 1-click copy, 1-click regression flagging into **Eval Cases**, two-way **Save as Lesson / Remove from lessons** toggle synced with **Harness → Learned Guardrails**, and **Clear Logs** (destructive confirmation popover; hides older entries visually while preserving immutable JSONL history on disk). |
| **Changes** | **A / M / D** status icon filters + sort menu. Auto-refreshes on tab appear and window focus return. | Flat file list with `+N / -M` deltas, **Multi-File Diff Viewer**, per-file **Revert** & **Revert All** (confirmation popovers), green **Commit** popover (`git add -A && commit`), and bottom-pinned **Unpushed Commits** panel with yellow **Push**. |
| **Artifacts** | Category filter bar, sort picker, and **Actor picker**. Auto-refreshes on tab appear and window focus return. | Color-coded extensions, safe in-app preview of `0o600` quarantined files (`<= 10 MB`, never written to `~/Downloads`), and **Delete Artifact** confirmation popover. |

### Multi-File Diff Viewer & External IDE Bridges

| Capability | Details |
| :--- | :--- |
| **Unified Diff Rendering** | Powered by a native read-only TextKit 2 syntax-highlighted diff engine with multi-hunk navigation, pinned file sidebar, and on-demand context expansion. |
| **Intent-Linked Diff Review** | Compact header controls open an on-demand **Context** popover (`#H-N` handoff attribution from the hot RAM blackboard, affected `.context/` modules & `IMPLEMENTS`/`USES` contracts, untracked file warnings) and a 1-click **Reject & Explain** popover that routes structured revision feedback straight to the active session's Prompt Composer. Also available inside the **Shadow Dry-Run** review modal. |
| **Workspace Isolation Modes** | Switch per session between **Standard**, **Git Branch / Worktree** (serialized detached worktrees), and **APFS Shadow Copy-on-Write** (instant clone). |
| **Supported External IDEs** | Auto-detects and launches **Xcode**, **Cursor**, **VS Code**, **Windsurf**, **Zed**, **Antigravity**, or any custom `.app` selected in **Settings → Appearance**. |
| **Zero-Raw-Error Normalization** | All sidebar and diff errors are normalized into clean, localized user-facing banners rather than raw system codes or stack dumps. |

---

## Practical Tips & Safety Guarantees

> [!TIP]
> **Instant Focus-Return Refresh:** Edit a file in Xcode, Cursor, or your external terminal and switch back to MCP COOP — both **Changes** and **Artifacts** refresh automatically the moment the window regains focus, so your diff list is always up to date without clicking Refresh.

> [!IMPORTANT]
> **Mandatory Confirmation on Every Destructive Action:** Whether you click **Revert File**, **Revert All**, **Delete Artifact**, or **Clear Logs**, MCP COOP always opens a focused confirmation popover before mutating files or resetting state. Header bulk actions (`Revert All`, `Clear Logs`) hide automatically when the list is empty.

### Workspace Isolation Comparison

| Mode | Best Used For | Key Behavior |
| :--- | :--- | :--- |
| **Standard** | Quick edits on your current working branch | Agents read and edit your active repository folder directly. |
| **Git Branch / Worktree** | Running parallel features or risky refactors | Creates an isolated detached Git worktree so parallel sessions never collide on working-tree files. |
| **APFS Shadow Copy-on-Write** | Speculative experiments & instant clones | Uses macOS APFS `clonefile` for near-instant, space-efficient workspace isolation. |

---

<p align="left">
  ← <a href="slash-commands-and-mentions.md">Slash Commands & @-Mentions</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md">Cognitive Engine: Loop vs Graph →</a>
</p>

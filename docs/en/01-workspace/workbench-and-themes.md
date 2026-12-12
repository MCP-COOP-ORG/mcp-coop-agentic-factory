# Workbench Shell, Projects & Native Themes

> **Docs:** [Home](../index.md) · **01. Workspace** · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Traditional AI coding tools lock you into a single narrow chat column. The moment an agent starts editing five files, running tests, and querying external tools, you have to bounce between separate windows just to understand what changed. **MCP COOP** brings your entire agentic workflow into one native **macOS 26** desktop workbench organized around a **4-slot Workbench Shell**: projects and conversations on the left, your live conversation or Orchestration Deck in the center, a responsive prompt composer or full login terminal at the bottom, and Git changes, logs, and quarantined artifacts on the right.

Every surface is engineered for long engineering sessions without visual fatigue. MCP COOP adopts **macOS 26 Tahoe Liquid Glass** popovers and floating capsules, a unified **24-slot semantic theme system** (`Light` and `Warm Graphite` with automatic macOS appearance sync), and instant **English / Russian** switching with zero restart. On the left, a smart single-project accordion and standalone **Scratch** workspace keep dozens of parallel sessions organized without cluttering your screen.

```mermaid
flowchart LR
    Lead["Slot 1 · Left Sidebar\nProjects · Scratch Chats\nMini-Rail (52pt) · ⌘F Search"]
    Center["Slot 2 · Center Stage\nConveyor Chat Timeline\n⇄ Orchestration Deck"]
    Bottom["Slot 3 · Bottom Dock\nPrompt Composer\n⇄ Built-In PTY Terminal (⌘J)"]
    Trail["Slot 4 · Right Sidebar\nGit Changes · Live Logs\nQuarantined Artifacts"]

    Lead --- Center --- Trail
    Center --- Bottom
```

---

## Real-World User Cases

### 1. Managing Multiple Repositories Without Sidebar Chaos
1. Open the left sidebar on the **Projects** tab and add your repositories via the folder button.
2. Click into your active project — MCP COOP pins the active project open while you browse. When you peek into a second repository to check a past session, the previously browsed inactive project folds automatically (**active-pinned single-project accordion**) so your sidebar never turns into an endless scroll.
3. Need to jump to a session buried in an archived folder? Press **`⌘F`** and type at least **3 characters** — matching projects and archive groups auto-expand immediately so you can open the session in one click.
4. Pin your highest-priority chats inside a project (`⌥⌘P`). Pinned sessions float to the top of their own project without reordering other projects in the list.

### 2. Brainstorming in Scratch, Then Promoting to a Real Project
1. Switch the left sidebar to **Conversations** and press **`⌘N`** to launch a standalone **Scratch** chat. MCP COOP provisions an isolated temporary workspace automatically so you can test ideas, draft scripts, or explore APIs without touching any repository.
2. Conversations organize cleanly into **Pinned**, **Scratch**, and **Archived** sections. If you open an empty chat and switch away without sending a message, MCP COOP automatically cleans up or reuses empty sessions so duplicate blank threads never accumulate.
3. Once a Scratch prototype turns into real engineering work, open its context menu and click **Promote to Project** — bind it to a local folder in one step while keeping your full conversation history intact.

### 3. Configuring Per-Project Trust, Themes & Live Localization
1. Open any project's menu in the sidebar and choose **Project Settings** to jump straight to that repository's configuration pane.
2. Toggle **Trusted Repository** (which unlocks local repository rules, skills, and trusted MCP endpoints) and manage its **Allowed Network Domains** allowlist for outbound agent requests.
3. Switch between **System**, **Light (`#FAF9F6`)**, and **Warm Graphite (`#191919`)** themes — or flip the UI between **English** and **Russian** — in **Settings → Appearance**. Every surface, chart, terminal ANSI palette, and Liquid Glass popover updates live without dropping your active stream or terminal session.

---

## Complete Reference & Under the Hood

### 4-Slot Workbench Shell Layout

| Slot | Default Content | Ergonomics & Behavior |
| :--- | :--- | :--- |
| **Header Bar** | Breadcrumbs (Active Project, Session, Branch, Search, Settings) | Shows active workspace context at a glance; quick access to Unified Settings (`⌘,`) and sidebar toggles. |
| **Leading Sidebar** | **Projects** tree & **Conversations** (`Scratch`) catalog | Toggles smoothly with **`⌘B`** (and swaps sides with **`⌥⌘S`**); supports `Recent` and `Name` sorting plus `Show / Hide Archived` (`⌥⇧⌘A`). |
| **Center Main** | **Conveyor Chat** or **Orchestration Deck** (`Pipeline`, `Harness`, `Context`, `Telemetry`) | Tabbed card container with transparent headers and zero layout jumps when switching views. |
| **Center Bottom** | **Prompt Composer** or **Built-In PTY Terminal** | Flip instantly between composing prompts and running shell commands with **`⌘J`**. |
| **Trailing Sidebar** | **Changes**, **Artifacts**, and **Logs** | Toggles with **`⌥⌘B`** (tabs `⌥⌘1..3`); chromeless icon filter bar, automatic refresh on tab switch and window focus return, mandatory confirmation popovers for destructive actions. |

### Sidebar Catalog & Session Lifecycle Rules

| Behavior | Exact Rule |
| :--- | :--- |
| **Active-Pinned Accordion** | The currently active project stays expanded while you inspect other projects; opening a different inactive project collapses the previously browsed inactive project. |
| **Search Auto-Expansion** | Filtering activates at **`>= 3` trimmed characters** and automatically expands every matching project and archive group. |
| **Encapsulated Pinning** | Pinning a session (`⌥⌘P`) floats it to the top of its owning project (sorted by recent activity) without changing the project's own sort order. |
| **Archive Auto-Switch** | Archiving the currently selected session (`⌥⌘A`) immediately switches focus to the next active session (preferring the same project). |
| **Empty Session Hygiene** | Unused empty chats (both Scratch and project-scoped) are automatically cleaned up or reused when switching sessions. |
| **Project Deletion Cascade** | Deleting a project removes both its project configuration and all owned sessions cleanly without leaking orphan threads into **Conversations**. |

### Native macOS 26 Visual System

| Dimension | Specification |
| :--- | :--- |
| **24-Slot Semantic ThemePalette** | Every surface, text hierarchy, border, shadow, modal backdrop, accent, and status tone resolves through 24 semantic slots across **Light (`#FAF9F6`)** and **Warm Graphite (`#191919`)**, synced to macOS appearance via live system observation. |
| **macOS 26 Liquid Glass** | Popovers and floating menus use native Liquid Glass surfaces (`nativeGlass`, `floatingGlass`, `floatingCapsule`) with automatic accessibility fallback when **Reduce Transparency** is enabled in macOS. |
| **Live Localization** | Full **English** and **Russian** coverage switched live from Settings with zero restart. |
| **Window & Focus Behavior** | Minimum window footprint `1200×760 pt` with hidden title bar ergonomics; closing popovers never steals focus into random text fields. |

### Essential Workspace Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`⌘B` / `⌥⌘B`** | Toggle left sidebar / toggle right inspector |
| **`⌘1` … `⌘5`** | Switch main tabs (`Chat`, `Pipeline`, `Harness`, `Context`, `Telemetry`) |
| **`⌥⌘1` … `⌥⌘3`** | Open right inspector tabs (`Changes`, `Artifacts`, `Logs`) |
| **`⌘F`** | Focus sidebar catalog search |
| **`⌘N` / `⇧⌘N`** | Start a new conversation / add a new project folder |
| **`⌥⌘↑` / `⌥⌘↓`** | Switch to previous / next conversation |
| **`⌥⌘P` / `⌥⌘A`** | Pin or unpin / archive the active conversation |
| **`⌘L` / `⌘J`** | Focus Prompt Composer / toggle Prompt ↔ PTY Terminal |
| **`⌘.`** | Stop active agent generation |
| **`⌘,`** | Open Unified Settings (customize all 40 shortcuts under **Shortcuts**) |

> See the complete 40-command catalog in **[Keyboard Shortcuts & FAQ](../06-settings-and-reference/keyboard-shortcuts-and-faq.md)**.

---

## Practical Tips & Common Patterns

> [!TIP]
> **Focus Mode on Smaller Screens:** Press **`⌘B`** and **`⌥⌘B`** to collapse the sidebars on a 13" or 14" MacBook display. You keep full access to the center stage (`⌘1..5`), bottom dock (`⌘J` / `⌘L`), and instant search (`⌘F`, which auto-opens the left sidebar).

> [!NOTE]
> **Automatic Empty-Chat Cleanup:** You never need to manually tidy up accidental clicks on **New Chat**. If you create a fresh Scratch or project session and switch away before sending a message, MCP COOP automatically reuses or clears it (controllable for Scratch sessions under **Settings → Conversations**).

### Troubleshooting Quick Checks

| Situation | What to Check |
| :--- | :--- |
| **Search isn't filtering the sidebar yet** | Catalog search activates at **3 or more characters** so short typos don't collapse your tree unnecessarily. |
| **Project rules or local MCP servers aren't loading** | Open **Project Settings** from the project's sidebar menu and confirm **Trusted Repository** is enabled. |
| **Theme doesn't match macOS Dark Mode** | Open **Settings → Appearance** and set Theme to **System** to follow macOS appearance transitions live. |

---

<p align="left">
  ← <a href="../index.md">Docs Home</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="conveyor-chat.md">Conveyor Group Chat →</a>
</p>

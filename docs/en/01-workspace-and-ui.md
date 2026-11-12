# 01 · Workspace & Native macOS UI

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/01-workspace-and-ui.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · **1. Workspace & UI** · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Single-pane chat windows hide what autonomous agents are actually doing — forcing developers to juggle terminals, Git clients, and log files across windows. **MCP Coop: Agentic Factory** delivers a purpose-built **three-column native macOS cockpit** where multi-agent orchestration, interactive code diffs, a live PTY shell, and quarantined artifacts stay synchronized in real time.

---

## 🖥️ Three-Column Cockpit Topology

```mermaid
flowchart LR
    subgraph Col1["1 · Adaptive Sidebar"]
        S1["Expanded 300pt ↔ 52pt Mini-Rail"]
        S2["2-Level Projects Tree & ⌘F Search"]
        S3["0o700 Scratch ↔ Project Promotion"]
    end

    subgraph Col2["2 · Central Workspace (70%)"]
        W1["Top Deck — Agents · Pipeline · Harness · Context · Telemetry"]
        W2["Timeline — Event-Sourced Turns, Tool Accordions & Atomic Undo"]
        W3["Bottom Slot — Native Prompt + Voice ↔ SwiftTerm PTY (⌘J)"]
    end

    subgraph Col3["3 · Real-Time Inspector (30%)"]
        I1["Logs — Newest-First Stream & Actor Badges"]
        I2["Changes — Compact Tree, STTextView Diff & IDE Launch"]
        I3["Artifacts — Quarantined Plans, Walkthroughs & Files"]
    end

    Col1 --> Col2 --> Col3
```

---

## ✨ Key User-Facing Capabilities

| Surface | What You Can Do | Why It Matters |
| :--- | :--- | :--- |
| **Adaptive Sidebar & `Scratch` Sessions** | Collapse to a `52pt` icon-only **Mini-Rail** (on either leading or trailing edge), filter via `⌘F`, pin/archive chats, or promote any isolated `Scratch` chat into a bound `Project` in one click. | Start prototyping immediately in a zero-trust sandbox without creating throwaway folders on disk. |
| **Multi-Agent Top Deck** | Switch between `[MA] Orchestrator` and resident subagents (`[SA-1..4]`), reorder/pin tiles, assign `[THK]/[DEC]/[EXC]` fallback model chains, and inspect live rotating activity rings. | Full transparency over which cognitive organ, skill, hook, or MCP server is active at any second. |
| **Interactive Timeline & Atomic `Undo`** | Navigate long sessions via the leading **prompt anchor dot-rail**, expand `26pt` tool step accordions with `+N / -M` stats, and click **`Undo to this point`** on any user message. | Atomically truncates chat history, all cognitive memory branches, telemetry ledgers, and optionally reverts modified workspace files. |
| **Native Composer & On-Device Dictation** | Auto-growing AppKit `NSTextView` (`100pt ↔ 220pt`) with upward-floating `/` and `@` autocomplete palettes, `+` file/connector chips, and live on-device Apple `SpeechAnalyzer` dictation. | Keyboard-first speed paired with zero-cloud-latency voice prompting. |
| **Integrated `SwiftTerm` Terminal (`⌘J`)** | Toggle the bottom card between **Prompt** and a full login PTY shell (`$SHELL -l`) pooled per conversation with automatic checkout directory sync and live 16-color ANSI theme adaptation. | Run builds or inspect Git state without leaving the conversation; terminal commands automatically refresh `Inspector → Changes`. |
| **TextKit 2 Diff Viewer & External IDEs** | Open a centered multi-file **`STTextView` Diff Viewer** from `Inspector → Changes`, expand collapsed context lines, selectively revert hunks/files, push unpushed commits, or open directly in *Xcode, Cursor, VS Code, Windsurf, Zed, or Antigravity*. | Code-review agent mutations with native macOS text performance before committing. |

---

## 🔧 Under the Hood

- **Custom Split Architecture**: Replaces rigid `NavigationSplitView` limitations with a zero-spacing custom split container supporting live `.leading` / `.trailing` sidebar placement and smooth `52pt` Mini-Rail collapse.
- **KVO Appearance & Zero-Byte Tokens**: Resolves `.system`, **Light (`#FAF9F6`)**, and **Warm Graphite (`#191919`)** palettes via KVO on `NSApp.effectiveAppearance` without SwiftUI `.preferredColorScheme` loops, backed by zero-memory-overhead layout and typography facades.
- **Instant Live Localization (`EN` / `RU`)**: Switches the entire macOS window hierarchy between System, English, and Russian on the fly via reactive `.lproj` bundle resolution — zero restart required.
- **Honest Production Baseline**: `Logs`, `Changes`, and `Artifacts` initialize with `0` mock items in production, streaming strictly verified session events and quarantined files.

---

<p align="left">
  ← <a href="../../README.md">Overview</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="02-ai-workflows-and-squad.md">02. AI Workflows, Cognitive Graph & Squad →</a>
</p>

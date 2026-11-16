# 01 · Modular Workbench Shell, DesignSystem & Native UI

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/01-workspace-and-ui.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · **1. Workspace & UI** · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Single-pane chat windows hide what autonomous agents are doing, while monolithic split views lock panels into rigid screen positions. **MCP COOP** replaces legacy `Sidebar / Workspace / Inspector` coupling with a **4-slot `WorkbenchShell`**, an isolated **`DesignSystem` (`90% SwiftUI / 10% AppKit`)**, **`7` independent `Feature*` widgets**, and a centralized **`ModalRouter` (`WorkbenchModalHostModifier`)**.

---

## 🖥️ Modular 4-Slot `WorkbenchShell` & `TabbedCardContainer`

```mermaid
flowchart LR
    subgraph Leading["Slot 1 · leadingSidebar"]
        FP["FeatureProjects — 2-Level Tree, ⌘F Search & 0o700 Scratch Promotion"]
    end

    subgraph Center["Slots 2 & 3 · centerMain + centerBottom"]
        FO["FeatureOrchestration (TabbedCardContainer) — Agents · Pipeline · Harness · Context · Telemetry"]
        FC["FeatureChat — Event-Sourced Timeline, Atomic Undo & Isolated PromptComposerStore"]
        FT["FeatureTerminal — Pooled SwiftTerm PTY ($SHELL -l, ⌘J) in centerBottom"]
    end

    subgraph Trailing["Slot 4 · trailingSidebar (TabbedCardContainer)"]
        FD["FeatureDiagnostics — Logs Stream, Quarantined Artifacts & Subagent Browser"]
        FSC["FeatureSourceControl — Git Changes, Worktrees & STTextView Diff Viewer"]
    end

    Leading --> Center --> Trailing
```

---

## ✨ Key User-Facing Capabilities & `7` Feature Widgets

| Module / Slot | What You Can Do | Architectural Isolation |
| :--- | :--- | :--- |
| **`FeatureProjects`** (`leadingSidebar`) | Collapse to a `52pt` **Mini-Rail**, filter via `⌘F`, pin/archive chats, or promote any isolated `Scratch` session into a bound `Project` in one click. | Reads `ProjectsStore`; dispatches actions via `Domain` `ProjectActionPort`. |
| **`FeatureOrchestration`** (`centerMain` / deck) | Switch between `[MA] Orchestrator` and resident subagents (`[SA-1..4]`), reorder/pin tiles, assign `[THK]/[DEC]/[EXC]` model chains, and inspect `Harness`, `Context`, and `Telemetry`. | Reads `OrchestrationStore`; zero direct coupling to `EngineRuntime`. |
| **`FeatureChat`** (`centerMain` + `centerBottom`) | Navigate long sessions via the prompt anchor rail, expand tool accordions, trigger **`Undo to this point`**, compose with `/` & `@` palettes, and dictate via on-device `SpeechAnalyzer`. | `PromptComposerStore` is isolated from `ChatSessionStore` so keystrokes never re-render the chat timeline. |
| **`FeatureTerminal`** (`centerBottom` toggle, `⌘J`) | Toggle the bottom card between **Prompt** and a pooled login PTY shell (`$SHELL -l`) synced to the active checkout/worktree with 16-color ANSI theme adaptation. | Encapsulates `SwiftTerm` exclusively inside `FeatureTerminal`. |
| **`FeatureSourceControl`** (`trailingSidebar`) | Review Git changes, open the centered multi-file **`STTextView` Diff Viewer**, expand context lines, revert hunks/files, push commits, or launch *Xcode, Cursor, VS Code, Windsurf, Zed, or Antigravity*. | Encapsulates `STTextView` exclusively inside `FeatureSourceControl`. |
| **`FeatureDiagnostics`** (`trailingSidebar`) | Inspect newest-first live logs with actor badges, preview quarantined artifacts (`0o600`), and monitor/take over the `[SA-4] Browser` session. | Reads `DiagnosticsStore`; zero direct `WebKit` or `EngineSandbox` imports. |
| **`FeatureSettings`** (Modal via `ModalRouter`) | Configure profile/appearance/language, LLM providers (Keychain-backed), and MCP connectors inside a unified modal host (`WorkbenchModalHostModifier`). | Reads `SettingsStore`; presented via `PresentationState.ModalRouter`. |

---

## 🎨 `DesignSystem` (`90% SwiftUI / 10% AppKit`)

- **23-Slot `ThemePalette` (`LightTheme` & `WarmGraphiteTheme`)**: Resolves `.system`, **Light (`#FAF9F6`)**, and **Warm Graphite (`#191919`)** via `SystemAppearanceObserver` KVO on `NSApp.effectiveAppearance` without SwiftUI `.preferredColorScheme` loops.
- **Zero-Hardcode Tokens**: All spacing, radii, strokes, opacities, control metrics, typography, and animations live in `DesignSystemScaleTokens` (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSControlMetrics`, `DSTypography`, `DSAnimation`), while all `67` SF Symbols are centralized in `AppSymbols` (`AppSymbols.swift` + `AppSymbols+Features.swift`).
- **Pure `.plain` Primitives & `10%` AppKit Capsules**: Controls (`DSButton`, `DSChip`, `DSTextField`, `DSDivider`, `TabbedCardContainer`) are built on `.plain` SwiftUI styles (zero `.bordered` / `.borderedProminent`), paired with focused `AppKit` capsules (`NSTextView`, `SwiftTerm`, `STTextView`) and instant live `.lproj` localization (`EN` / `RU`).

---

<p align="left">
  ← <a href="../../README.md">Overview</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="02-ai-workflows-and-squad.md">02. AI Workflows, Cognitive Graph & Squad →</a>
</p>

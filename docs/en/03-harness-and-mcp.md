# 03 · Harness Wizard & Live MCP Ecosystem

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/03-harness-and-mcp.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · **3. Harness & MCP** · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Configuring agent instructions, skills, lifecycle hooks, and Model Context Protocol (MCP) servers usually requires hand-editing scattered JSON files and restarting processes. **The Harness Wizard** auto-discovers `Global` and `Local` capabilities in real time via `EngineRuntime/Harness`, loads built-in blueprints from `SystemHarness` (`Bundle.module`), and runs encapsulated `EngineRuntime/MCP` transports (`internal import MCP`) with `PlatformServices` Keychain secret isolation.

---

## 🪄 Harness Discovery, Compilation & MCP Topology

```mermaid
flowchart LR
    subgraph Sources["Dual-Scope Discovery & SystemHarness"]
        G["Global (~/.mcp-coop/ & ~/.agents/)"]
        L["Local (.agents/, .claude/, .mcp.json) — Trust Gated"]
        B["SystemHarness (Bundle.module Typed Loader, 0 fatalError)"]
    end

    subgraph Wizard["FeatureOrchestration (Harness & Pipeline) + EngineRuntime/Harness"]
        T["Interactive Tile Binding (✓ ↔ +) & Per-Role Overrides"]
        P["Mode-Aware Prompt Compiler (Loop vs Graph)"]
    end

    subgraph MCPRuntime["EngineRuntime/MCP (internal import MCP, swift-sdk 0.12.1)"]
        STD["Stdio Server under EngineSandbox Seatbelt Channel"]
        HTTP["Streamable HTTP + OAuth 2.1 (PKCE S256) + MacOSKeychainService"]
        PD["Progressive Disclosure — Eager (≤ 20) vs Lazy Bridge"]
    end

    Sources --> Wizard
    Wizard --> P
    Wizard --> MCPRuntime
```

---

## 🧩 Four Pillars of the Harness Wizard

| Harness Pillar | Discovery & Formats | Live UX & Runtime Behavior |
| :--- | :--- | :--- |
| **`[RULE]` Engineering Rules** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` across Global and Local scopes | Parsed by `EngineRuntime/Harness` with heading outlines and token estimates; toggled cleanly in `FeatureOrchestration → Harness`. |
| **`[SKILL]` AAIF Skills** | `SKILL.md` packages (`agentskills.io` frontmatter + `scripts/` & `references/`) | Supports `user-invocable`, `disable-model-invocation`, and `argument-hint`; syncs live with the `/` command palette and `<available_skills>`. |
| **`Hooks` Lifecycle Gates** | Built-in Swift hooks + `hooks.json` (`SessionStart`, `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`) | External script hooks require an explicit **`SHA-256` trust digest** before running inside `EngineSandbox/Seatbelt`; `PreToolUse` can block unsafe tool calls. |
| **`MCP` Connectors** | `mcp_config.json`, `.mcp.json`, plus curated presets (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) | Live connection badges (`Connected`, `Auth Required`, `Error`) in `FeatureSettings` / `FeatureOrchestration`, 1-click auth/health check, and `+ Add Context → Connectors` quarantine. |

---

## 🔌 Encapsulated MCP Architecture (`EngineRuntime/MCP`)

- **Strict SDK Isolation (`internal import MCP`)**: `mcp-swift-sdk` (`0.12.1`) is imported exclusively inside `EngineRuntime/MCP` via `internal import MCP` — zero SDK types leak into `Domain`, `PresentationState`, or `Feature*`.
- **Sandboxed `Stdio` & Keychain-Backed `HTTP`**:
  - Local `Stdio` servers run inside a bidirectional POSIX pipe channel under `EngineSandbox/Seatbelt` (`/usr/bin/sandbox-exec`) with `MCP Roots`-scoped file access and hard denials on `~/.ssh`, `~/.aws`, `.git/hooks`, `.agents`, and `.env*`.
  - Remote `Streamable HTTP` connectors use native `OAuth 2.1 + PKCE (S256)` and `PlatformServices.MacOSKeychainService` (`zero plaintext secrets` in config JSON).
- **Cognitive `ToolAnnotations` Routing**:
  - In `Graph Engineering`, `[THK]` receives direct access only to read-only MCP tools (`readOnlyHint == true`), `[DEC]` remains 100% tool-free, and mutating/destructive MCP tools are routed to `[EXC]` or surfaced via `ModalRouter` (`Allow Once`, `Sign In`, `Deny`).
- **Smart Progressive Disclosure (`Eager <= 20` vs `Lazy`)**:
  - Up to `20` active MCP tools register full JSON schemas (`Eager`). Above `20` tools, the compiler switches to `<available_mcp_tools>` XML plus a single `call_mcp_tool` bridge.
- **Automatic `MCP Roots` Sync**: Switching between `Scratch`, `Project`, or `Git Worktree` checkouts automatically updates `roots/list` and emits `notifications/roots/list_changed`.

---

## 📚 Typed `SystemHarness` (`Bundle.module`) & Zero-Trust `/learn`

- **Typed `SystemHarness` Loader (Zero `fatalError`)**: Built-in orchestrator/subagent prompts, `Loop`/`Graph` workflows, tool guidelines, and slash templates live in `SystemHarness/Resources/Dataset/` and load via `Bundle.module` using typed errors — zero `Bundle.main`, zero `fatalError`, and zero multiline prompt strings in Swift.
- **Host-Confirmed `/learn` Workflow**: Agents can never write directly to `.agents/` or `~/.mcp-coop/config/`. Instead, `/learn` emits a structured `<harness_learn_proposal>` reviewed by the user in a non-blocking banner (`Local` vs `Global` scope) and written atomically by the host, refreshing `Harness` tiles and `/` commands immediately.

---

<p align="left">
  ← <a href="02-ai-workflows-and-squad.md">02. AI Workflows & Squad</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="04-context-caching-and-telemetry.md">04. Context Graph, Caching & Telemetry →</a>
</p>

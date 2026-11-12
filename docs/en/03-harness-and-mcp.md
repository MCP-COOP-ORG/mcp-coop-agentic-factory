# 03 · Harness Wizard & Live MCP Ecosystem

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/03-harness-and-mcp.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · **3. Harness & MCP** · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Configuring agent instructions, skills, lifecycle hooks, and Model Context Protocol (MCP) servers usually requires hand-editing scattered JSON files and restarting processes. **The Harness Wizard** auto-discovers `Global` and `Local` capabilities in real time, binds them interactively to each agent's `Pipeline`, and runs official `MCP` transports inside Seatbelt with `OAuth 2.1 + PKCE` and Keychain secret isolation.

---

## 🪄 Harness Discovery, Compilation & MCP Topology

```mermaid
flowchart LR
    subgraph Sources["Dual-Scope Discovery & Bundled Blueprint"]
        G["Global (~/.mcp-coop/ & ~/.agents/)"]
        L["Local (.agents/, .claude/, .mcp.json) — Trust Gated"]
        B["Bundled SystemHarness Dataset (Markdown + JSON)"]
    end

    subgraph Wizard["Workspace → Harness & Pipeline"]
        T["Interactive Tile Binding (✓ ↔ +) & Per-Role Overrides"]
        P["Mode-Aware Prompt Compiler (Loop vs Graph)"]
    end

    subgraph MCPRuntime["Official MCP Runtime (swift-sdk 0.12.1)"]
        STD["Stdio Server under Seatbelt Streaming Channel"]
        HTTP["Streamable HTTP + OAuth 2.1 (PKCE S256) + Keychain"]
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
| **`[RULE]` Engineering Rules** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` across Global and Local scopes | Parses heading outlines and token weight estimates; toggles cleanly in/out of compiled agent prompts. |
| **`[SKILL]` AAIF Skills** | `SKILL.md` packages (`agentskills.io` frontmatter + `scripts/` & `references/`) | Supports `user-invocable`, `disable-model-invocation`, and `argument-hint`; syncs live with the `/` command palette and `<available_skills>`. |
| **`Hooks` Lifecycle Gates** | Built-in Swift hooks + `hooks.json` (`SessionStart`, `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`) | External script hooks require an explicit **`SHA-256` trust digest** before running inside Seatbelt; `PreToolUse` can block unsafe tool calls. |
| **`MCP` Connectors** | `mcp_config.json`, `.mcp.json`, plus curated presets (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) | Live connection badges (`Connected`, `Auth Required`, `Error`), 1-click popover auth/health check, and `+ Add Context → Connectors` resource quarantine. |

---

## 🔌 Production-Grade MCP Architecture (`mcp-swift-sdk 0.12.1`)

- **Sandboxed `Stdio` & Authenticated `HTTP`**:
  - Local `Stdio` servers run inside a bidirectional POSIX pipe channel under `/usr/bin/sandbox-exec` with `MCP Roots`-scoped file access and hard denials on `~/.ssh`, `~/.aws`, `.git/hooks`, `.agents`, and `.env*`.
  - Remote `Streamable HTTP` connectors use native `OAuth 2.1 + PKCE (S256)` and **macOS Keychain** (`zero plaintext secrets` in config JSON).
- **Cognitive `ToolAnnotations` Routing**:
  - In `Graph Engineering`, `[THK]` receives direct access only to read-only MCP tools (`readOnlyHint == true`), `[DEC]` remains 100% tool-free, and mutating/destructive MCP tools are routed to `[EXC]` or surfaced via an interactive user escalation banner (`Allow Once`, `Sign In`, `Deny`).
- **Smart Progressive Disclosure (`Eager <= 20` vs `Lazy`)**:
  - When active MCP tools total `<= 20`, full JSON schemas are registered directly (`Eager`). Above `20` tools, the compiler automatically switches to a compact `<available_mcp_tools>` XML summary plus a single `call_mcp_tool` bridge — preventing context window bloat.
- **Automatic `MCP Roots` Sync**: Switching between `Scratch`, `Project`, or `Git Worktree` checkouts automatically updates `roots/list` and emits `notifications/roots/list_changed`.

---

## 📚 Zero-Hardcode `SystemHarness` & Zero-Trust `/learn`

- **Declarative `SystemHarness` Module**: Every built-in orchestrator/subagent prompt, `Loop`/`Graph` workflow, tool guideline, and slash command template lives as pure Markdown/JSON resources rendered via typed `{{PLACEHOLDER}}` tokens — zero multiline prompt strings in Swift code.
- **Host-Confirmed `/learn` Workflow**: Agents can never write directly to `.agents/` or `~/.mcp-coop/config/`. Instead, `/learn` emits a structured `<harness_learn_proposal>` reviewed by the user in a non-blocking banner (`Local` vs `Global` scope) and written atomically by the host, refreshing `Harness` tiles and `/` commands immediately.

---

<p align="left">
  ← <a href="02-ai-workflows-and-squad.md">02. AI Workflows & Squad</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="04-context-caching-and-telemetry.md">04. Context Graph, Caching & Telemetry →</a>
</p>

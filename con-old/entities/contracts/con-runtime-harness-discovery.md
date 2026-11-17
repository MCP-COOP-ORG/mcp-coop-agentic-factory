---
id: "contract:runtime.harness-discovery"
entityType: "Contract"
title: "Harness Discovery & Binding"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-07"
superseded_by: null
tags: ["harness-discovery", "pipeline-binding", "skills-parser", "rules-parser", "mcp-config", "hooks-config"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Harness Discovery & Binding (`contract:runtime.harness-discovery`)

> Governs real-time Global and Local harness discovery for Rules, Skills, Hooks, and MCP servers, interactive Harness-to-Pipeline binding, and 4-badge synchronization on `[MA]`.

## 1. Scope & Architectural Invariants
- Replaces hardcoded demo tiles with live filesystem discovery across `Global` (`~/.mcp-coop/`) and `Local` (project root, `.agents/`, `.claude/`) directories via `WorkspaceHarnessScanner`.
- Parses multi-format configurations (`AGENTS.md`/`CLAUDE.md`/`GEMINI.md` rules, `SKILL.md` frontmatter, `hooks.json` lifecycle events, and `mcp_config.json`/`.mcp.json` servers) into `HarnessCatalogSnapshot`.
- Synchronizes interactive `checkmark` <-> `+` binding toggles in `Workspace -> Harness` with `Workspace -> Pipeline` projections, `[MA]` tile badges, and per-session persistence.

## 2. Acceptance Criteria
- **`AC-1` (Honest Runtime & Dual-Scope Discovery):** Scans `Global` (`~/.mcp-coop/`) and `Local` project roots for rules, skills, hooks, MCP configs, and plugin bundles without static mock tiles.
- **`AC-2` (Active-Event-Only Hooks Parsing):** Parses `hooks.json` lifecycle events (`SessionStart`, `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`) and emits a tile only when at least one non-empty command is attached.
- **`AC-3` (`[RULE]` & `[SKILL]` Parsing):** Distinguishes `Harness -> Rules / Skills` tiles with `[RULE]` (markdown heading count and token estimate) and `[SKILL]` (`SKILL.md` frontmatter `name`, `description`, and `scripts/`/`references/` counts).
- **`AC-4` (MCP Server Parsing):** Parses `"mcpServers"` entries (`Stdio` command/args or `Streamable HTTP` URL) from `mcp_config.json` and `.mcp.json` into `HarnessMCPServerDescriptor`.
- **`AC-5` (Leading `Local` / `Global` Scope Chip):** Places `.scopeLocal` (`folder.fill`) or `.scopeGlobal` (`globe`) at `tags[0]` on every `Harness` and `Pipeline` tile with the canonical source path in its tooltip.
- **`AC-6` (Default-On Binding & Pipeline Projection):** Enables all discovered harness items by default (`checkmark`), toggling to `+` when disabled and projecting enabled `Hooks` and `MCP` tiles into `Workspace -> Pipeline`.
- **`AC-7` (4 Real Harness Badges on `[MA]`):** Displays `Skills (N)`, `Rules (N)`, `Hooks (N)`, and `MCP (N)` bottom tag chips on the `[MA] Orchestrator` tile with active item names in each tooltip.
- **`AC-8` (Session & Catalog Persistence):** Persists `disabledHarnessIDsByAgent` and tile ordering in `SessionWorkspaceSnapshot` (`manifest.json`) while syncing bound IDs to `~/.mcp-coop/config/agents.json`.

## 3. Key Protocols & Domain Types
- **`HarnessCatalogSnapshot` & `HarnessEntityDescriptor`** — Polymorphic domain snapshot and entity model unifying discovered `Rule`, `Skill`, `HookEvent`, and `MCPServer` items with `HarnessScope`.
- **`WorkspaceHarnessScanning`** — Core runtime protocol implemented by `WorkspaceHarnessScanner` to discover and deduplicate Global and Local harness files.
- **`HarnessSkillFrontmatterParser` & `HarnessRuleDocumentParser`** — Dedicated parsers extracting `SKILL.md` YAML metadata and markdown heading outlines/token estimates.
- **`HarnessTileBuilder`** — Maps `HarnessCatalogSnapshot` and per-agent disabled IDs into `Workspace -> Harness` and `Workspace -> Pipeline` tile models.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

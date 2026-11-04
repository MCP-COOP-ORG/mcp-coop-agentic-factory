---
id: "contract:runtime.harness-discovery"
entityType: "Contract"
title: "Real-Time Global & Local Harness Discovery, Multi-Format Parsing (Rules, Skills, Hooks, MCP), Interactive Harness-to-Pipeline Binding & [MA] 4-Badge Sync Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "swiftui", "harness", "pipeline", "skills", "rules", "hooks", "mcp", "discovery", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/HarnessDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentManifestDomainModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Runtime/Harness/WorkspaceHarnessScanner.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessRuleParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessSkillParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessHooksParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPParser.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSampleTileCatalog.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceAgentSession.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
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

# Contract: `Real-Time Harness Discovery, Multi-Format Parsing & Pipeline Binding` (`contract:runtime.harness-discovery`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-9`), unified polymorphic domain entities (`HarnessEntityDescriptor`, `HarnessCatalogSnapshot`), filesystem discovery rules across `Global` (`~/.mcp-coop/`) and `Local` (project folder) roots, multi-format parsing (`agents.md`, `agentskills.io` `SKILL.md`, `hooks.json`, `mcp_config.json`/`.mcp.json`), interactive `checkmark` $\leftrightarrow$ `+` binding in `Harness`, live `Pipeline` projection, and 4-badge synchronization (`Skills`, `Rules`, `Hooks`, `MCP`) on `[MA] Orchestrator`.

## Specification Acceptance Criteria (`AC-1 .. AC-9`)
* **`AC-1` (Honest Runtime Without Mocks & Dual-Scope Discovery `Global` + `Local`)**:
  - Static hardcoded demo tiles (`Pre-Tool Guard`, `xcode-tools`, `Clean Architecture & SOLID`, etc.) are removed from default live runtime initialization.
  - `WorkspaceHarnessScanner` (`WorkspaceHarnessScanning`) automatically scans:
    1. **`Global` (`~/.mcp-coop/`)**: `AGENTS.md`, `config/rules/*.md`, `config/skills/*/SKILL.md`, `config/hooks.json`, `config/mcp_config.json`, and plugin bundles inside `config/plugins/*/`.
    2. **`Local` (Project Root when `WorkspaceAuthority.mode == .projectFolder`)**: root `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.agents/rules/*.md`, `.agents/skills/*/SKILL.md`, `.claude/skills/*/SKILL.md`, `.agents/hooks.json`, `.claude/hooks.json`, `.claude/hooks/hooks.json`, `.agents/mcp_config.json`, `.mcp.json`, and plugin bundles inside `.agents/plugins/*/` and `.claude-plugin/`.
  - In `Scratch` sessions, the global `~/.mcp-coop/` profile (plus any customizations inside the scratch folder) is scanned; promoting `Scratch -> Project` or switching sessions immediately rescans the active harness.
* **`AC-2` (`Hooks` Parsing & Active-Event-Only Granularity)**:
  - Parses `hooks.json` groups (skipping groups with `"enabled": false`) and lifecycle events (`SessionStart`, `PreToolUse`, `PostToolUse`, `PreInvocation`, `UserPromptSubmit`, `PostInvocation`, `Stop`).
  - Emits an individual `HookEvent` tile **only for lifecycle events that are declared and have at least one non-empty command attached**. Empty events are omitted.
  - Displays `Local`/`Global` as `tags[0]`, `Scripts (N)` (with attached command strings in tooltip), and `Events`/`Matchers` (when matchers exist); the `i` button tooltip summarizes the group, event, commands, and timeouts.
* **`AC-3` (`Skills` & `Rules` Parsing in `Harness -> Rules / Skills`)**:
  - Tiles in `Harness -> Rules / Skills` are distinguished by a top-row `codeBadge`: **`[RULE]`** for rules and **`[SKILL]`** for skills.
  - **`Skill` (`SKILL.md` per `agentskills.io`)**: parses YAML frontmatter (`name`, `description`, optional `compatibility`, `allowed-tools`) and counts files in `scripts/` and `references/`. Title = `name`, `i` tooltip = `description` (+ `compatibility`/`allowed-tools`), tags = `Local`/`Global` + `Scripts (N)` / `Files (N)`.
  - **`Rule` (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `rules/*.md` per `agents.md`)**: deduplicated by canonical path; extracts `#`/`##` Markdown headings (`Rules (N)`) and token estimate (`Tokens: NK`). Title = file name (or `<plugin> / <file>`), `i` tooltip = source path + heading outline.
* **`AC-4` (`MCP` Server Parsing from `mcp_config.json` & `.mcp.json`)**:
  - Parses `"mcpServers"` entries (`Stdio` via `command` + `args` or `Streamable HTTP` via `url` / `serverUrl`).
  - Title = server key, tags = `Local`/`Global` + `Commands` / `Resources` transport summary, `i` tooltip = full transport command/URL and environment variable keys.
* **`AC-5` (Leading `Local` / `Global` Scope Chip at `tags[0]`)**:
  - Every tile in `Harness` (`Rules / Skills`, `MCP`, `Hooks`) and `Pipeline` (`Hooks`, `MCP`) places the scope chip first in the bottom row (`tags[0]`):
    - **`Local`** (`.scopeLocal`, icon `folder.fill`) for project-scoped items;
    - **`Global`** (`.scopeGlobal`, icon `globe`) for `~/.mcp-coop/` items.
  - Hovering over the scope chip displays the source path (and plugin name, if bundled) in the native tooltip.
* **`AC-6` (Default-On Binding, `checkmark` $\leftrightarrow$ `+` Toggle in `Harness` & `Pipeline` Projection)**:
  - All discovered harness entities are **enabled by default** (`!disabledHarnessIDs.contains(id)`).
  - In **`Harness`**, `topAccessory` renders `AppSymbols.checkmark` when enabled and `AppSymbols.plus` when disabled.
  - Clicking `topAccessory` in `Harness` toggles the entity's binding for the selected agent:
    - Enabled `Hooks` and `MCP` appear in **`Pipeline -> Hooks`** and **`Pipeline -> MCP`** with `topAccessory = .activityRing(activeCount: nil, isSpinning: false)`.
    - Disabled entities are immediately removed from `Pipeline` while remaining in `Harness` with `AppSymbols.plus`.
* **`AC-7` (4 Real Harness Badges on `[MA] Orchestrator` Tile)**:
  - `AgentManifestDescriptor` includes `boundRules: [String]` alongside `boundSkills`, `boundHooks`, and `boundMCPServers`.
  - The `[MA] Orchestrator` tile in `Workspace -> Agents` displays 4 bottom tag chips: **`Skills (N)`**, **`Rules (N)`**, **`Hooks (N)`**, **`MCP (N)`**, each listing the active item names in its tooltip.
* **`AC-8` (Persistence of `disabledHarnessIDs` & Pin/Drag Order)**:
  - Explicitly disabled harness IDs (`disabledHarnessIDsByAgent`) and tile pin/order snapshots are persisted in `SessionWorkspaceSnapshot` (`manifest.json` & `workspace-scene-state.json`), and active bindings are synchronized to `~/.mcp-coop/config/agents.json`.
* **`AC-9` (Iteration Scope Boundary)**:
  - Injecting parsed `Rules` and `Skills` text into `LLMChatRequest.systemPrompt`, sub-agent harness slicing, and global customization UI in `Settings` are deferred to subsequent tasks.

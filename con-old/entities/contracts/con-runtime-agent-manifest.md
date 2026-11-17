---
id: "contract:runtime.agent-manifest"
entityType: "Contract"
title: "AAIF Agent Manifest Schema"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-07"
superseded_by: null
tags: ["agent-manifest", "aaif", "orchestrator", "subagent-spawning", "agents-json"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: AAIF Agent Manifest Schema (`contract:runtime.agent-manifest`)

> Defines the AAIF-aligned agent manifest schema, persistent `~/.mcp-coop/config/agents.json` catalog, default `[MA] Orchestrator` tile projection, and runtime system prompt injection.

## 1. Scope & Architectural Invariants
- Establishes the declarative identity, system prompt, bound harness resources (`Skills`, `Rules`, `Hooks`, `MCP`), and allowed harness commands for `[MA] Orchestrator` and dynamically spawned subagents (`[SA]`).
- Persists agent configurations in `~/.mcp-coop/config/agents.json` via `AgentCatalogStore` while keeping bundled system prompts synchronized with `SystemHarness` when `isCustomSystemPrompt == false`.
- Bridges `Domain` manifest models (`AgentManifestDescriptor`) to `Core/Runtime` prompt compilation and `Features/Workspace` agent tiles without hardcoded UI mocks.

## 2. Acceptance Criteria
- **`AC-1` (Default `[MA] Orchestrator` Launch Invariant):** Boots `AgentActorTag.defaultWorkspaceAgents` with a single `.pinnedLocked` `[MA] Orchestrator` tile displaying an idle activity ring that spins only during live LLM generation.
- **`AC-2` (AAIF-Aligned `AgentManifestDescriptor` Schema):** Models `id`, `actorTag`, `name`, `version`, `description`, `systemPrompt`, `isCustomSystemPrompt`, `capabilities`, `boundSkills`, `boundRules`, `boundMCPServers`, `boundHooks`, and `harnessCommands`.
- **`AC-3` (`agents.json` Persistence Store):** Saves and loads `AgentCatalogConfiguration` at `~/.mcp-coop/config/agents.json` via `AgentCatalogStore`, seeding `defaultOrchestratorConfiguration()` when no file exists on disk.
- **`AC-4` (Dynamic `[MA]` Tile Tags & `i` Tooltip):** Builds the `[MA]` tile from `AgentManifestDescriptor` with 4 count chips (`Skills`, `Rules`, `Hooks`, `MCP`) and an `i` tooltip listing the agent version, description, and declarative harness commands.
- **`AC-5` (`systemPrompt` Injection into Live Streaming):** Resolves the active agent's `AgentManifestDescriptor` on prompt submission and injects its compiled system prompt into `LLMChatRequest.systemPrompt`.
- **`AC-6` (Zero Magic Tokens & Clean Code):** Centralizes `agents.json` paths, harness command kinds, and default role metadata in `SandboxTokens`, `SystemHarness`, and `AgentManifestDomainModels`.
- **`AC-7` (Multi-Agent Squad Extensibility):** Preserves `AgentActorTag.sampleMultiAgentSquad` and subagent manifest factories for parallel `[SA-1..3]` session isolation and testing.

## 3. Key Protocols & Domain Types
- **`AgentManifestDescriptor`** — Codable domain entity describing an agent's AAIF card metadata, system prompt, bound harness IDs, and allowed `AgentHarnessCommandDescriptor` list.
- **`AgentCatalogConfiguration`** — Root configuration container holding all registered agent manifests and providing lookup by `AgentActorTag`.
- **`AgentCatalogStoring`** — Persistence protocol implemented by `AgentCatalogStore` for reading and writing `~/.mcp-coop/config/agents.json`.
- **`AgentHarnessCommandKind`** — Enumerates core declarative harness capabilities (`spawn_subagent`, `bind_skill`, `bind_mcp`, `query_context`, `propose_harness_edit`, and coding tools).

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-system-harness]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

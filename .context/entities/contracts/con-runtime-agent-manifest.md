---
id: "contract:runtime.agent-manifest"
entityType: "Contract"
title: "Default Orchestrator ([MA]), AAIF Agent Manifest Schema (agents.json), Harness Commands & System Prompt Injection Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-03"
superseded_by: null
tags: ["macos", "swift", "swiftui", "agent", "aaif", "orchestrator", "manifest", "harness", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/AgentManifestDomainModels.swift"
  - "agentic-factory/Domain/Models/AgentActorModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Persistence/AgentStore/AgentCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/ModelCatalogStore.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Core/Components/AppInfoTileView.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSampleTileCatalog.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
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

# Contract: `Default Orchestrator & AAIF Agent Manifest Schema` (`contract:runtime.agent-manifest`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-7`), AAIF-aligned domain entities (`A2A v1.0 Agent Card`, `AGENTS.md` system prompt, `Agent Skills`, `MCP`, and `Harness Commands`), persistence schema (`~/.mcp-coop/config/agents.json`), and runtime `systemPrompt` injection for the default `[MA] Orchestrator` agent.

## Specification Acceptance Criteria (`AC-1 .. AC-7`)
* **`AC-1` (Default `[MA] Orchestrator` in `Workspace -> Agents`)**:
  By default, `AgentActorTag.defaultWorkspaceAgents` contains only a single real agent: `[MA] Orchestrator` (`.mainAgent`). Static demo sub-agents (`[SA-1..3]`) are removed from default app launch (`AgentActorTag.sampleMultiAgentSquad` preserves multi-agent test capability and future dynamic spawning). The `[MA] Orchestrator` tile is locked at the top (`.pinnedLocked`), selected by default (`isActive: true`), and displays an idle non-spinning activity ring (`.activityRing(activeCount: nil, isSpinning: false)`) that spins only during live LLM generation (`isStreaming == true`).
* **`AC-2` (AAIF-Aligned `AgentManifestDescriptor` & `AgentCatalogConfiguration` Schema)**:
  `Domain/Models/Runtime/AgentManifestDomainModels.swift` defines `AgentManifestDescriptor` (`id`, `actorTag`, `name`, `version`, `description`, `systemPrompt`, `capabilities`, `boundSkills`, `boundMCPServers`, `boundHooks`, `harnessCommands`, `updatedAt`) and `AgentCatalogConfiguration`, including the declarative registry of core harness commands (`spawn_subagent`, `bind_skill`, `bind_mcp`, `query_context`, `propose_harness_edit`).
* **`AC-3` (`~/.mcp-coop/config/agents.json` Persistence & Shared JSON Store)**:
  `AgentCatalogStore` (`AgentCatalogStoring`) persists `AgentCatalogConfiguration` to `~/.mcp-coop/config/agents.json` using unified generic JSON config helpers on `SandboxTokens` (`loadJSONConfig` / `saveJSONConfig` shared with `ModelCatalogStore`). When `agents.json` does not yet exist on disk, `AgentCatalogStore` initializes and returns `AgentCatalogConfiguration.defaultOrchestratorConfiguration()`.
* **`AC-4` (Dynamic `[MA]` Tile Tags & `i` Tooltip with Harness Commands)**:
  `WorkspaceSampleTileCatalog.makeDefaultAgentTiles` builds the `[MA] Orchestrator` tile from its `AgentManifestDescriptor`:
  - Title from `manifest.name` (`"Orchestrator"`), badge `[MA]`.
  - Second-row tag chips for bound `Skills (N)` and `MCP (N)` with tooltips listing the bound items.
  - `infoTooltip` on the bottom-right `i` accessory displaying the agent card header (`Orchestrator v1.0.0`), description, and the list of declarative harness commands (`Commands`).
* **`AC-5` (`systemPrompt` Injection into Live `[THK]` Streaming)**:
  When a prompt is submitted, `WorkspaceRuntimeCoordinator.executeThinkingStreamWithFallback` resolves the active agent's `systemPrompt` from `agentCatalogConfiguration.manifest(for: actorTag)` and passes it in `LLMChatRequest.systemPrompt`.
* **`AC-6` (Zero Magic Tokens & Clean Code)**:
  All file names (`agents.json`), harness command identifiers, default system prompt, and strings reside in centralized token registries (`SandboxTokens`, `AgentManifestDomainModels`, `AppStrings`).
* **`AC-7` (Unit & UI Test Verification)**:
  Unit and UI tests verify single-orchestrator launch invariants, `AgentCatalogStore` persistence round-trips, `systemPrompt` delivery in `LLMChatRequest`, and multi-agent session isolation via `AgentActorTag.sampleMultiAgentSquad`.

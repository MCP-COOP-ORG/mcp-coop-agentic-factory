---
id: "flow:app.harness-control-deck-and-mcp-configuration"
entityType: "Workflow"
title: "Harness Control Deck Per-Agent Configuration, Role Defaults & MCP Lifecycle Workflow"
summary: "End-to-end flow from workspace/global harness discovery and MCP session pooling through per-agent Role Defaults and Session Overrides into the 5-ribbon Harness Control Deck."
layer: "Composition"
status: "active"
updated_at: "2026-12-09"
tags: ["harness-control-deck", "role-defaults", "mcp-connectors", "agent-configuration"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration-harness]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-mcp]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "USES"
    target: "[[con-harness-control-deck]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
---
# Harness Control Deck Per-Agent Configuration, Role Defaults & MCP Lifecycle Workflow

End-to-end flow linking the 5-ribbon `Harness Control Deck` UI (clean `Agents` tiles without session preset or blueprint catalog rows, plus `Rules`, `Skills`, `Hooks`, `MCP Servers`), `OrchestrationStore+Harness`, `@concurrent` persistence/MCP ports, `AgentCatalogStore`, `MCPSessionPool`, and per-agent turn compilation in `RuntimeTurnOrchestrator`.

## 1. Execution Pipeline
- **Step 1 (Non-Blocking Hydration in `AppComposition` -> `PresentationState`):** `LiveOrchestrationAndInspectorPorts.loadOrchestration` invokes `@concurrent` helpers in `LivePorts+HarnessExecution` to load `HarnessCatalogSnapshot`, `SessionWorkspaceSnapshot` (`disabledHarnessIDsByAgent`, `mcpRibbonSnapshot`, `harnessRibbonSnapshotsByKind`), `AgentCatalogStore.roleDefaultDisabledHarnessIDsByAgent`, `MCPConnectorPresetCatalog.allPresets`, and configured Keychain keys into `OrchestrationStore`.
- **Step 2 (Deterministic Projection in `Domain`):** `OrchestrationStore+Harness` evaluates `HarnessEffectiveStateResolver` (`Session Override` -> `Role Default` -> `Coordinator` default-on / `child specialist` default-off), computes per-agent token budgets and `Eager <= 20` vs `Lazy` MCP disclosure status, and orders ribbons via `HarnessEntityOrderEngine` (`Rules`/`Skills` `Pinned -> Unpinned`, `Hooks` chronological `lifecycleSortOrder`) and `HarnessMCPOrderEngine` (`Pinned -> Active -> Inactive`).
- **Step 3 (Interactive Mutations, Role Defaults & MCP Operations):** User toggles, `Pin`/Drag-and-Drop reorders, `Save Default` / `Reset`, `Health Check`, Keychain/OAuth 2.1 auth, deep-linked preset-driven MCP CRUD (`SettingsModalWidget` `.settings(.connectors(...))` -> `ConnectorsSectionView` + `MCPConnectorFormView`), and `Open File` dispatch through `OrchestrationActionPort` to `@concurrent` `manifest.json` / `agents.json` / `MacOSKeychainService` / `MCPSessionPool` / `WorkspaceSystemService` handlers.
- **Step 4 (Per-Agent Runtime Enforcement in `EngineRuntime`):** On the next turn for `Coordinator` or child specialist, `RuntimeTurnOrchestrator` and `AgentKernel+TurnExecution` resolve that actor's effective disabled harness set via `HarnessEffectiveStateResolver` and apply it to `HarnessSystemPromptBuilder` and `MCPProgressiveDisclosureCompiler`.

## 2. Behavioral & Failure Guarantees
- **G1 (Main-Thread & KV-Cache Safety):** All disk I/O, Keychain access, and MCP handshakes run off `@MainActor` inside `@concurrent` helpers (`SE-0461`); toggling harness items mid-turn never aborts an active stream and takes effect deterministically on the next turn.
- **G2 (Zero Plaintext Secrets & Clean Session Isolation):** MCP secrets persist strictly in `MacOSKeychainService` (never in `.mcp.json` or `mcp_config.json`), and switching sessions or deleting an MCP server cleanly resets active popovers, hover tooltips, and persisted ribbon snapshots.

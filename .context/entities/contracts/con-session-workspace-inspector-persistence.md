---
id: "contract:runtime.session-workspace-inspector-persistence"
entityType: "Contract"
title: "Session-Scoped Workspace & Inspector Persistence, Honest Model Module Toggle, and Newest-First Real Logs Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-03"
superseded_by: null
tags: ["macos", "swift", "swiftui", "session", "workspace", "inspector", "persistence", "models", "logs", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Core/Components/AppInspectorScaffoldPrimitives.swift"
  - "agentic-factory/Features/AgentLogs/ViewModels/AgentLogsViewModel.swift"
  - "agentic-factory/Features/Inspector/ViewModels/InspectorViewModel.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceAgentSession.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/ContentView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:sidebar.projects-conversations"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Session-Scoped Workspace & Inspector Persistence` (`contract:runtime.session-workspace-inspector-persistence`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-7`) for isolating and persisting `Workspace` and `Inspector` state per conversation (`~/.mcp-coop/sessions/<sessionID>/manifest.json`) across conversation switches and app relaunches, enforcing honest `[THK]/[DEC]/[EXC]` model toggle state without hidden fallback when toggled OFF, and displaying only real session logs in `Inspector -> Logs` ordered newest-first (`at: 0`).

## Specification Acceptance Criteria (`AC-1 .. AC-7`)
* **`AC-1` (Honest `[THK] / [DEC] / [EXC]` Model Toggle Without Hidden Fallback)**:
  When a module chain (`[THK]`, `[DEC]`, `[EXC]`) has no explicit override (`nil`), it resolves to `[defaultModel]` and `isModelExplicitlyEnabled` returns `true` (toggle switch `ON`, badge `Models (1)`). When the user turns the toggle `OFF` in the `+` popover, an explicit empty array `[]` is stored for that module: `isModelExplicitlyEnabled` returns `false`, `resolvedActiveChain` returns `[]` (no hidden fallback to `defaultModel`), the module tile displays `Not Connected` with `Models (0)`, and submitting a prompt when `[THK]` is empty emits the no-model warning.
* **`AC-2` (Per-Conversation Isolation of `[THK] / [DEC] / [EXC]` Model Chains)**:
  Toggling models in `[THK] / [DEC] / [EXC]` within a conversation persists in that conversation's `SessionWorkspaceSnapshot.moduleChainsByAgent` inside `manifest.json` without mutating other conversations' customized chains.
* **`AC-3` (Full `Workspace` Snapshot in `AgentSessionManifest`)**:
  `AgentSessionManifest` persists `workspaceSnapshot: SessionWorkspaceSnapshot?` containing `selectedAgentCode`, `agentListSnapshot` (`orderedTileIDs`, `pinnedTileIDs`, `selectedTileID`), per-agent `SessionAgentWorkspaceSnapshot` (`selectedTabRawValue`, `columnTilesByTabAndKind` for all tabs and columns, `promptDraftText`), and `moduleChainsByAgent`.
* **`AC-4` (Full `Inspector` Snapshot, Real Session Logs Only, and Newest-First Ordering)**:
  - `AgentLogsViewModel.makeDefaultSampleItems()` returns `[]` (zero hardcoded fake logs in runtime).
  - `AgentLogsViewModel.appendEntry(...)` inserts new log entries at index `0` (`Newest-First`), and `replaceWithRuntimeRecords(_:)` reverses chronological `JSONL` records so the newest log is always at the top without scrolling.
  - `AgentSessionManifest` persists `inspectorSnapshot: SessionInspectorSnapshot?` (`selectedTabRawValue`, `selectedLogCriterionRawValue`, `selectedChangeCriterionRawValue`, `selectedArtifactCriterionRawValue`, `collapsedChangeDirectories`, `collapsedArtifactCategories`).
* **`AC-5` (Deterministic Restoration on Conversation Switch and New Conversation Creation)**:
  Switching conversations in `Sidebar` restores that conversation's `SessionWorkspaceSnapshot`, `SessionInspectorSnapshot`, conversation history, and real `JSONL` logs. Creating a new conversation resets `Workspace` and `Inspector` to clean defaults with the `Default` model enabled.
* **`AC-6` (App Relaunch Restoration & Empty Scratch Cleanup Guard)**:
  App relaunch restores the last active session (or fallback scene snapshot `~/.mcp-coop/config/workspace-scene-state.json` if clicked before any session existed) and protects `Scratch` sessions with `hasCustomWorkspaceOrInspectorState == true` from premature deletion in `cleanupEmptyScratchSessionIfUnused`.
* **`AC-7` (Clean Code & Verification)**:
  Zero magic tokens, strict `Domain <- Core <- Features` layer boundaries, `0 errors, 0 warnings` in `BuildProject(buildForTesting: true)`, and comprehensive unit and UI tests.

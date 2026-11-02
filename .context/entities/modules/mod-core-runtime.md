---
id: "module:core.runtime"
entityType: "Module"
title: "Core Offline Agent Runtime Kernel & Dual-Contour Hook Engine"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swift", "actor", "runtime", "hooks", "sha256", "telemetry"]
source_files:
  - "agentic-factory/Core/Runtime/Hooks/BuiltInSessionStartHook.swift"
  - "agentic-factory/Core/Runtime/Hooks/ExternalScriptHookRunner.swift"
  - "agentic-factory/Core/Runtime/Hooks/HookPipelineDispatcher.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: `Core.Runtime` (`module:core.runtime`)

## Responsibility
Houses the actor-isolated offline agent runtime (`AgentKernel`), the dual-contour hook execution pipeline (`BuiltInSessionStartHook`, `ExternalScriptHookRunner` with `SHA-256` verification against `AppProfileStore.trustedHookDigests`, and `HookPipelineDispatcher`), and the `@MainActor` telemetry bridge (`WorkspaceRuntimeCoordinator`) streaming runtime logs into `Inspector -> Logs`.

## Key Types
* [`BuiltInSessionStartHook`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/BuiltInSessionStartHook.swift#L15-L83) — Native Swift `SessionStart` hook verifying the workspace boundary (`Scratch 0o700` or `Project Folder`), reading `.context/index.md` when available, and emitting localized telemetry records (`AC-9`, `AC-10`).
* [`ExternalScriptHookRunner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/ExternalScriptHookRunner.swift#L16-L154) & [`HookPipelineDispatcher`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/HookPipelineDispatcher.swift#L15-L89) — Enforces `SHA-256` script digest verification before executing external hooks inside `SandboxProcessRunner` (`AC-9`).
* [`AgentKernel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Kernel/AgentKernel.swift#L22-L324) — Reentrancy-safe `actor` depending on `ScratchWorkspaceProviding` & `ProjectConfigStoring`, managing session bootstrap and restoration (`restoreOrBootstrapSession` via `lastActiveSessionID`), automatic cleanup of unused empty `Scratch` folders (`autoCleanEmptyScratchSessions`), `SessionStart` and `UserPromptSubmit` hook dispatch, `SubagentContextSlice` encapsulation (`AC-8`), `Scratch -> Project` promotion (`AC-1`), and `JSONL` event persistence (`AC-7`, `AC-10`).
* [`WorkspaceRuntimeCoordinator`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift#L16-L130) — `@MainActor @Observable` coordinator connecting `AgentKernel`, `AppProfileStoring`, and `AgentEventBus` to UI callbacks without coupling `Core` to `Features` (`AC-10`).

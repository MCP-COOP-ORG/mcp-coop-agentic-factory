---
id: "module:core.runtime"
entityType: "Module"
title: "Core Offline Agent Runtime Kernel, Session Catalog Service & Dual-Contour Hook Engine"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "actor", "runtime", "catalog", "hooks", "sha256", "telemetry", "llm", "sse", "fallback", "worktree", "changes"]
source_files:
  - "agentic-factory/Core/System/WorkspaceSystemService.swift"
  - "agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/AST/SwiftASTSymbolScanner.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphNodeParser.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphIntegrityValidator.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ObsidianGraphBridgeService.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/WorkspaceContextGraphScanner.swift"
  - "agentic-factory/Core/Runtime/Harness/WorkspaceHarnessScanner.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessRuleParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessSkillParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessHooksParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Prompt/HarnessSystemPromptBuilder.swift"
  - "agentic-factory/Core/Runtime/Hooks/BuiltInSessionStartHook.swift"
  - "agentic-factory/Core/Runtime/Hooks/ExternalScriptHookRunner.swift"
  - "agentic-factory/Core/Runtime/Hooks/HookPipelineDispatcher.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/OpenAIToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/AnthropicToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/URLSessionLLMStreamingClient.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolArgumentDecoder.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolDispatcher.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/ReadFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/WriteFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/EditFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/SearchCodebaseToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/RunCommandToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/QueryContextToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "IMPLEMENTS"
    target: "contract:sidebar.projects-conversations"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:runtime.harness-discovery"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:workspace.agent-output-timeline"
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
Houses the actor-isolated offline agent runtime (`AgentKernel`), the session & project catalog service with `JSONL` history/log/changes replay (`SessionCatalogService`), the macOS system integration adapter (`WorkspaceSystemIntegrating` / `MacOSWorkspaceSystemService`), the dual-contour hook execution pipeline (`BuiltInSessionStartHook`, `ExternalScriptHookRunner` with `SHA-256` verification against `AppProfileStore.trustedHookDigests`, and `HookPipelineDispatcher`), and the `@MainActor` telemetry, catalog, and changes coordinator (`WorkspaceRuntimeCoordinator`).

## Key Types
* [`WorkspaceSystemIntegrating` & `MacOSWorkspaceSystemService`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/System/WorkspaceSystemService.swift#L18-L70) — `@MainActor` protocol and macOS implementation isolating `NSOpenPanel`, `NSWorkspace`, and `NSPasteboard` (`AC-1`, `AC-7`, `AC-8`).
* [`SessionCatalogService`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift#L16-L276) — Dedicated `Sendable` service for project registration/deduplication (`AC-2`), manifest mutations, session deletion, `Scratch -> Project` promotion, checkout metadata enrichment (`enrichAuthorityWithCheckoutMetadata`), and per-agent `JSONL` conversation, log, and `.fileChanged` replay (`loadSessionChangedFiles`).
* [`BuiltInSessionStartHook`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/BuiltInSessionStartHook.swift#L15-L83), [`ExternalScriptHookRunner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/ExternalScriptHookRunner.swift#L16-L154), & [`HookPipelineDispatcher`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Hooks/HookPipelineDispatcher.swift#L15-L89) — Enforces `SHA-256` script digest verification before executing external hooks inside `SandboxProcessRunner` (`AC-9`).
* [`AgentKernel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Kernel/AgentKernel.swift#L25-L690) — Reentrancy-safe `actor` managing session bootstrap/restoration, auto-titling on first prompt (`makeAutoTitle`), orphan manifest cleanup on unused empty `Scratch` sessions, `SessionStart` and `UserPromptSubmit` hook dispatch, `SubagentContextSlice` encapsulation (`AC-8`), `Scratch -> Project` promotion (`AC-1`), session checkout isolation switching (`setSessionIsolationMode` between `.directCheckout` and `.isolatedSnapshot`), and `JSONL` event persistence including `.fileChanged` (`recordFileChange`).
* [`WorkspaceRuntimeCoordinator`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift#L20-L825) — `@MainActor @Observable` coordinator connecting `AgentKernel`, `SessionCatalogService`, `WorkspaceChangesScanning`, `AppProfileStoring`, and `AgentEventBus` to UI callbacks (`onLogRecordEmitted`, `onSidebarCatalogDidChange`, `onConversationHistoryLoaded`, `onSessionLogsReplaced`, `onSessionChangesReplaced`, `onActiveAuthorityDidChange`).

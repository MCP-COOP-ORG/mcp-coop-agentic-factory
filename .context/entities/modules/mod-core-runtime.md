---
id: "module:core.runtime"
entityType: "Module"
title: "Agent Runtime & Context Engine"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-10"
superseded_by: null
tags: ["agent-kernel", "react-loop", "sse-streaming", "context-graph-scanner", "harness-scanner", "hook-dispatcher", "coding-tools"]
source_files:
  - "agentic-factory/Core/System/WorkspaceSystemService.swift"
  - "agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/AST/SwiftASTSymbolScanner.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/TechStack/Dataset/tech-stack-signatures.json"
  - "agentic-factory/Core/Runtime/ContextGraph/TechStack/BundledTechStackCatalogLoader.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/TechStack/TechStackManifestDependencyExtractor.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/TechStack/WorkspaceTechStackScanner.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphNodeParser.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphIntegrityValidator.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphTokenEstimator.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ObsidianGraphBridgeService.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/WorkspaceContextGraphScanner.swift"
  - "agentic-factory/Core/Runtime/Harness/WorkspaceHarnessScanner.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessRuleParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessSkillParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessHooksParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPConfigParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPConfigWriter.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessLearningWriter.swift"
  - "agentic-factory/Core/Runtime/Harness/Prompt/HarnessSystemPromptBuilder.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandCatalogService.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandInputParser.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandExecutionGate.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandOutputExtractor.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SessionContextCompactionService.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/UITestSlashMockRuntimeSupport.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPSandboxStdioTransport.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPKeychainTokenStorage.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPSessionPool.swift"
  - "agentic-factory/Core/Runtime/MCP/Catalog/MCPConnectorPresetCatalog.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPToolSchemaAdapter.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPProgressiveDisclosureCompiler.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPResourceAttachmentService.swift"
  - "agentic-factory/Core/Runtime/Hooks/BuiltInSessionStartHook.swift"
  - "agentic-factory/Core/Runtime/Hooks/ExternalScriptHookRunner.swift"
  - "agentic-factory/Core/Runtime/Hooks/HookPipelineDispatcher.swift"
  - "agentic-factory/Core/Runtime/Cache/BranchPromptCacheCoordinator.swift"
  - "agentic-factory/Core/Runtime/Cache/ToolOutputReadCacheStore.swift"
  - "agentic-factory/Core/Runtime/Cache/CacheAwareContextCompactor.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/LLMPromptCacheWirePolicy.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/OpenAIToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/Codecs/AnthropicToolWireCodec.swift"
  - "agentic-factory/Core/Runtime/LLM/LLMRateLimitThrottleCoordinator.swift"
  - "agentic-factory/Core/Runtime/LLM/URLSessionLLMStreamingClient.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolArgumentDecoder.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolDispatcher.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/ReadFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/WriteFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/EditFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/SearchCodebaseToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/RunCommandToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/QueryContextToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/MCPToolCallExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveNodeChainExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveBranchContextStore.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveDecisionNodeRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveExecutionNodeRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/AgentCognitiveGraphRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+MCPConnectors.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+ExecutionEngine.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+SlashCommands.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:runtime.agent-caching"
  - type: "IMPLEMENTS"
    target: "contract:runtime.token-telemetry"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:runtime.cognitive-state-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "IMPLEMENTS"
    target: "contract:runtime.llm-models"
  - type: "IMPLEMENTS"
    target: "contract:runtime.agent-manifest"
  - type: "IMPLEMENTS"
    target: "contract:runtime.coding-tools-react"
  - type: "IMPLEMENTS"
    target: "contract:runtime.harness-discovery"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "IMPLEMENTS"
    target: "contract:sidebar.projects-conversations"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:workspace.agent-output-timeline"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:system.harness"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Agent Runtime & Context Engine (`module:core.runtime`)

> Orchestrates the actor-isolated agent kernel, autonomous ReAct coding loop, in-memory Context Graph and Swift AST scanner, harness discovery, and LLM streaming pipeline.

## 1. Architectural Responsibility
- Powers the `Core` offline-first agent runtime, bridging background actor execution (`AgentKernel`) to `@MainActor` UI state via `WorkspaceRuntimeCoordinator`.
- Manages session lifecycle, iterative `[THK] -> Tool Call -> [EXC]` ReAct turns, dual-contour lifecycle hooks, and real-time `JSONL` telemetry streaming.
- Enforces strict sandbox path validation on all tool executions and zero-fallback `SCHEMA.md` validation on `.context/` knowledge graphs.

## 2. Key Subsystems & Types
- **`AgentKernel` & `WorkspaceRuntimeCoordinator`** — Reentrancy-safe runtime actor and `@MainActor` coordinator managing sessions, worktree isolation, checkpoint undo, and UI synchronization.
- **`AgentReActLoopRunner`, `AgentCognitiveGraphRunner` & `AgentToolDispatcher`** — Autonomous multi-step ReAct loop and `[THK] ⇄ [DEC] → [EXC]` state-graph runners with `AgentToolArgumentDecoder` smart subpath resolution (`resolveSingleSubdirectoryFallback` / `resolveSingleSubdirectoryParentFallback`) and actionable tool dispatch feedback.
- **`WorkspaceContextGraphScanner`, `ContextGraphNodeParser` & `QueryContextToolExecutor`** — Multi-root `.context/` scanner, strict YAML frontmatter parser, 4-contour integrity validator, Obsidian bridge service, and compact `<neighbor_node>` slice executor.
- **`SwiftASTSymbolScanner`** — Zero-dependency lexical state machine extracting Swift declarations (`struct`, `class`, `actor`, `enum`, `protocol`, `func`) with `#L` line anchors.
- **`WorkspaceHarnessScanner` & `HarnessSystemPromptBuilder`** — Discovers global (`~/.mcp-coop/`, `~/.agents/`) and workspace (`.agents/`, `.claude/`) rules, skills, MCP servers, and hooks to compile system prompts.
- **`URLSessionLLMStreamingClient` & Tool Wire Codecs** — Native SSE streaming client and bidirectional OpenAI/Anthropic tool-call wire codecs with automatic `[THK]/[DEC]/[EXC]` model failover.
- **`SessionCatalogService` & `HookPipelineDispatcher`** — Project/session catalog manager and dual-contour hook pipeline running built-in Swift hooks alongside sandboxed external scripts.

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-token-telemetry]], [[con-runtime-sandbox]], [[con-runtime-llm-models]], [[con-runtime-agent-manifest]], [[con-runtime-coding-tools-react]], [[con-runtime-harness-discovery]], [[con-runtime-context-graph]], [[con-session-workspace-inspector-persistence]], [[con-sidebar-projects-conversations]], [[con-inspector-changes-worktree]], [[con-inspector-artifacts-context]], [[con-agent-output-interactive-timeline]]
- **Depends On:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-localization]], [[mod-system-harness]]
- **Governed By:** [[dec-2026-11-02-runtime-sandbox-architecture]]

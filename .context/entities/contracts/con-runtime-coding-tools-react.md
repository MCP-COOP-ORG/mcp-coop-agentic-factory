---
id: "contract:runtime.coding-tools-react"
entityType: "Contract"
title: "Autonomous ReAct Coding Tools"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-08"
superseded_by: null
tags: ["react-loop", "coding-tools", "tool-dispatcher", "wire-codec", "seatbelt-exec"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Contracts/AgentToolContracts.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolArgumentDecoder.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolDispatcher.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/ReadFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/WriteFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/EditFileToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/SearchCodebaseToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/RunCommandToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/QueryContextToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Autonomous ReAct Coding Tools (`contract:runtime.coding-tools-react`)

> Specifies the multi-step ReAct coding loop, dual-protocol SSE tool-calling wire codecs, active harness prompt compilation, and boundary-validated workspace tool executors with ACI smart subpath resolution.

## 1. Scope & Architectural Invariants
- Transforms `[MA] Orchestrator` and subagents into autonomous coding agents capable of iterative reasoning and tool execution (`maxReActIterations = 15`) with `[THK] -> [EXC]` cognitive module routing.
- Guards all file and shell tools (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`, `query_context`) with `PathCanonicalizer` (`CVE-2026-48124`), `PreToolUse`/`PostToolUse` hooks, Seatbelt sandboxing, and `Anthropic ACI Smart Subpath Resolution`.
- Encapsulates wire-level OpenAI and Anthropic tool-call serialization and Google Gemini `thought_signature` round-tripping inside `Core/Runtime/LLM` codecs.

## 2. Acceptance Criteria
- **`AC-1` (Open-Closed Tool Contract & Tokens):** Centralizes tool names, JSON schema keys, and execution limits (`maxReadLines = 800`, `maxOutputBytes = 46_080`, `defaultCommandTimeoutMs = 30_000`) in `AgentToolTokens`, with dedicated `AgentToolExecuting` implementations.
- **`AC-2` (Active Harness Prompt Injection & Skill Disclosure):** Compiles the system prompt from `manifest.systemPrompt`, mode workflow, enabled `Rules`, `<context_graph_index>`, and the `<available_skills>` XML catalog for on-demand `SKILL.md` reading.
- **`AC-3` (Dual-Protocol Streaming Tool Codecs & `thought_signature`):** Accumulates fragmented SSE `tool_calls` and `input_json_delta` chunks in `OpenAIToolWireCodec` and `AnthropicToolWireCodec`, preserving Gemini `thought_signature` across turns.
- **`AC-4` (Boundary-Validated File Tools & ACI Smart Subpath Resolution):** Enforces `WorkspaceBoundaryValidating` across `ReadFileToolExecutor`, `WriteFileToolExecutor`, `EditFileToolExecutor`, and `SearchCodebaseToolExecutor`, automatically resolving relative subpaths omitted without the single top-level target folder prefix (`resolveSingleSubdirectoryFallback` for existing files and `resolveSingleSubdirectoryParentFallback` for new file creation in `write_file`) and returning actionable top-level directory hints on missing paths.
- **`AC-5` (Seatbelt-Sandboxed `run_command` Tool):** Executes `/bin/zsh -c` commands through `SandboxProcessRunner` with a sterile `CleanEnvironmentBuilder` environment and bounded output/timeouts.
- **`AC-6` (`PreToolUse` / `PostToolUse` Hook Gate, Actionable Unknown-Tool Feedback & Telemetry):** Runs `PreToolUse` hooks before tool invocation (aborting on `.block` verdict), returns the explicit list of registered workspace tools if an unregistered tool name is called, and runs `PostToolUse` hooks afterward while emitting structured logs to `Inspector -> Logs`.
- **`AC-7` (`AgentReActLoopRunner` & `[THK] -> [EXC]` Routing):** Iterates up to `15` steps, streaming live tool step accordions into the conversation timeline, routing tool-continuation turns through `[EXC]` when active, and emitting a deterministic fallback completion summary if a turn ends after silent tool calls.
- **`AC-8` (Clean Code & Zero God Files):** Keeps every tool executor, codec, and loop runner focused on a single responsibility with zero hardcoded prompt strings in Swift.

## 3. Key Protocols & Domain Types
- **`AgentToolExecuting` & `AgentToolArgumentDecoder`** — Protocol implemented by each atomic coding tool executor and shared argument/path resolver with ACI smart subpath fallback.
- **`AgentToolDispatching` (`AgentToolDispatcher`)** — Coordinator routing `AgentToolCall` requests through `PreToolUse`/`PostToolUse` hooks and the matching `AgentToolExecuting` implementation.
- **`AgentReActLoopRunner`** — Multi-turn execution engine orchestrating LLM streaming, tool dispatch, incremental JSONL checkpointing, and `[THK]`/`[EXC]` routing.
- **`OpenAIToolWireCodec` & `AnthropicToolWireCodec`** — Wire adapters encoding tool definitions/results and decoding streamed tool call deltas.
- **`HarnessSystemPromptBuilder`** — Façade delegating active harness prompt assembly and read-only skill directory authorization to `SystemHarnessPromptCompiler`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-system-harness]], [[mod-core-runtime]], [[mod-core-sandbox]], [[mod-feature-agent-output]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

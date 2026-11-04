---
id: "contract:runtime.coding-tools-react"
entityType: "Contract"
title: "Autonomous Self-Hosting Coding Loop (ReAct Engine, 5 Core Tools, Active Harness Prompt Injection & [EXC]/[THK] Routing) Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "runtime", "react", "tools", "harness", "llm", "seatbelt", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Contracts/AgentToolContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Runtime/Harness/Prompt/HarnessSystemPromptBuilder.swift"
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
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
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

# Contract: `Autonomous Self-Hosting Coding Loop` (`contract:runtime.coding-tools-react`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-9`) for transforming `[MA] Orchestrator` into an autonomous coding agent with:
1. Active Harness system prompt injection (`Rules` + `<available_skills>` XML catalog with progressive `SKILL.md` disclosure).
2. Wire-level `Tool Calling` for both OpenAI-Compatible (`POST /v1/chat/completions`) and Anthropic Messages (`POST /v1/messages`) SSE streams.
3. 5 atomic `SRP` coding tools (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`) guarded by `PathCanonicalizer` (`CVE-2026-48124`), `HookPipelineDispatcher` (`PreToolUse` / `PostToolUse`), and `SandboxProcessRunner` (`Seatbelt`).
4. Multi-step `AgentReActLoopRunner` with `[THK]` $\rightarrow$ `[EXC]` cognitive module routing and inline `▸ [TOOL]` chat telemetry.

## Acceptance Criteria (`AC-1 .. AC-9`)
* **`AC-1` (`OCP` Tool Contract & `Zero Magic Tokens`)**:
  All tool names (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`), JSON schema keys, limits (`maxReadLines = 800`, `maxOutputBytes = 46_080`, `defaultCommandTimeoutMs = 30_000`, `maxReActIterations = 15`), and prompt XML tags reside in `AgentToolTokens`. Each tool conforms to `AgentToolExecuting` in its own dedicated file inside `Core/Runtime/Tools/Executors/`.
* **`AC-2` (Active Harness System Prompt Injection & Progressive Skill Disclosure)**:
  `HarnessSystemPromptBuilder` composes the active agent's `systemPrompt` from `manifest.systemPrompt`, full contents of enabled `Rules`, and the `<available_skills>` XML catalog (`<name>`, `<description>`, `<location>`) for enabled `Skills`, granting read-only access to enabled skill directories for on-demand `read_file` loading.
* **`AC-3` (Dual-Protocol Streaming Tool Codecs & Gemini `thought_signature` Round-Trip)**:
  `OpenAIToolWireCodec` and `AnthropicToolWireCodec` encode `tools` and `.tool` results and accumulate fragmented SSE `tool_calls` / `input_json_delta` chunks into `AgentToolCall` values. For Google/Gemini models on OpenAI-compatible endpoints, `OpenAIToolWireCodec` extracts `extra_content.google.thought_signature` into `AgentToolCall.thoughtSignature` and echoes it back on subsequent turns (using Google's `"skip_thought_signature_validator"` sentinel for cross-model `[THK]` $\rightarrow$ `[EXC]` or fallback handoffs, while omitting `extra_content` when targeting non-Google models).
* **`AC-4` (4 Boundary-Validated File Tools)**:
  `ReadFileToolExecutor`, `WriteFileToolExecutor`, `EditFileToolExecutor`, and `SearchCodebaseToolExecutor` enforce `WorkspaceBoundaryValidating` (`CVE-2026-48124`) and record file modifications to `Inspector -> Changes` and `Artifacts`.
* **`AC-5` (`Seatbelt`-Sandboxed `run_command` Tool)**:
  `RunCommandToolExecutor` runs shell commands inside `SandboxProcessRunner` (`/bin/zsh -c`) with `CleanEnvironmentBuilder` and bounded output/timeouts.
* **`AC-6` (`PreToolUse` / `PostToolUse` Hooks & Telemetry)**:
  `AgentToolDispatcher` executes `PreToolUse` hooks before running any tool (blocking execution if verdict is `.block`) and `PostToolUse` hooks afterward, emitting structured logs to `Inspector -> Logs`.
* **`AC-7` (`AgentReActLoopRunner` & `[THK]` $\rightarrow$ `[EXC]` Routing)**:
  Iterates up to `maxReActIterations = 15`, streaming `▸ [TOOL] ...` status lines into the chat output and routing tool-continuation steps through the `[EXC]` model chain when configured (falling back to `[THK]`).
* **`AC-8` & `AC-9` (Clean Code Audit & Unit/UI Verification)**:
  Verified with zero God files, zero compiler warnings, and unit tests for prompt building, wire codecs, tool executors, and the `ReAct` loop runner.

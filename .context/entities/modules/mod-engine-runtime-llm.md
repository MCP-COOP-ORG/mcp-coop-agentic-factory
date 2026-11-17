---
id: "mod:engine-runtime.llm"
entityType: "Module"
title: "EngineRuntime — LLM"
summary: "EngineRuntime — LLM module within build unit EngineRuntime (11 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["llm"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/AnthropicToolWireCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsChainExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsWireRequestCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsWireResponseCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMHTTPErrorMapper.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMModelFailoverChainRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMPromptCacheWirePolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMRateLimitThrottleCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/OpenAIToolWireCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/URLSessionLLMDecisionsClient.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/URLSessionLLMStreamingClient.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/LLMRateLimitAndFailoverChainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/LLMToolAndDecisionsWireCodecsTests.swift"
relations: []
---
# EngineRuntime — LLM

EngineRuntime — LLM module within build unit EngineRuntime (11 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

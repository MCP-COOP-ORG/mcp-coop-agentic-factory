---
id: "mod:engine-runtime.llm"
entityType: "Module"
title: "EngineRuntime — LLM"
summary: "URLSession SSE streaming clients, non-generative System One Decisions API client, OpenAI/Anthropic wire codecs, and per-model RPM/TPM/RPD failover coordinator."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["llm-streaming", "decisions-api", "model-failover"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/AnthropicToolWireCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsChainExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsWireRequestCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/DecisionsWireResponseCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMHTTPErrorMapper.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMModelFailoverChainRunner+Models.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMModelFailoverChainRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMPromptCacheWirePolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMRateLimitThrottleCoordinator+DailyQuota.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMRateLimitThrottleCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/OpenAIToolWireCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/URLSessionLLMDecisionsClient.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/URLSessionLLMStreamingClient.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/LLMRateLimitAndFailoverChainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/LLMRateLimitHeaderExtractorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/LLMToolAndDecisionsWireCodecsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/PersonalQuotaAndDailyRPDTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-llm-streaming-and-decisions-wire]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
---
# EngineRuntime — LLM

URLSession SSE streaming clients, non-generative System One Decisions API client, OpenAI/Anthropic wire codecs, and per-model RPM/TPM/RPD failover coordinator.

## 1. Architectural Role
- Streams OpenAI-compatible and Anthropic Messages SSE tool/text deltas (with fail-fast 30s request timeouts and collision-safe parallel tool-call index accumulation) and executes calibrated 0-output-token Decisions API evaluations.
- Coordinates per-slot (Thinking, Decision, Execution) primary-to-fallback model rotation, 429 Retry-After cooldowns, per-model RPM/TPM/RPD enforcement (active even under global unlimited mode), instant failover or clean daily-quota exhaustion stops at 100% RPD, and canonical KV-cache breakpoint serialization.

## 2. Hard Invariants & Boundaries
- Wire codecs use deterministic sorted-key JSON serialization to preserve server KV-cache prefixes and remain strictly separated from URLSession I/O.
- Local preflight and network failures (missing API key, invalid endpoint, unconfigured model, offline network errors) never consume daily RPD quota; runs 100% off the main thread with zero UI or localization dependencies.

## 3. State & Data Rules
- Tracks rolling-minute RPM/TPM windows and cooldowns inside MutexBox-backed LLMRateLimitThrottleCoordinator, delegates persistent UTC RPD accounting to ModelDailyQuotaStore, and publishes local quota snapshots without overriding higher-priority HTTP provider headers.

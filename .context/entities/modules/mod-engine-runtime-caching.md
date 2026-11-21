---
id: "mod:engine-runtime.caching"
entityType: "Module"
title: "EngineRuntime — Caching"
summary: "Five-contour prompt and tool caching subsystem managing 5m server KV-prefix pinning, SHA-256 read deduplication, and observation masking compaction."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-21"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["kv-cache", "context-compaction", "read-deduplication"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/BranchPromptCacheCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/CacheAwareContextCompactor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Caching/ToolOutputReadCacheStore.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AgentCachingAndCompactorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EngineRuntimeTestHelpers.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/RuntimeOrchestrationFacadesTests+Fixtures.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
---
# EngineRuntime — Caching

Five-contour prompt and tool caching subsystem managing 5m server KV-prefix pinning, SHA-256 read deduplication, and observation masking compaction.

## 1. Architectural Role
- Maintains frozen system/tool prompt prefixes within 5-minute TTL windows while injecting dynamic <context_graph_delta> blocks.
- Deduplicates repeated file reads via SHA-256 content hashes (ToolOutputReadCacheStore) and masks stale tool observations during /compact.

## 2. Hard Invariants & Boundaries
- Never mutates historical prefix turns while a branch KV window is warm; forbids direct disk I/O, network requests, or UI dependencies.

## 3. State & Data Rules
- Tracks per-branch prefix hashes, warm/cold TTL timestamps, and invalidated file path digests in thread-safe memory.

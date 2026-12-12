---
id: "mod:engine-sandbox.persistence"
entityType: "Module"
title: "EngineSandbox — Persistence"
summary: "Crash-safe ~/.mcp-coop/ storage layer for append-only JSONL session/handoff/telemetry ledgers, SHA-256 large blobs, 0o600 quarantined artifacts, and JSON catalogs."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-08"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["jsonl-ledger", "artifact-quarantine", "local-persistence"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentCatalogStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentEventBus.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AppProfileStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLHandoffLedgerStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLSessionEventStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLTelemetryStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/ModelCatalogStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/ModelDailyQuotaStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/ProjectConfigStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SecurityAuditLedgerStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionArtifactStore+PromptAttachments.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionArtifactStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionBlobStore.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AgentCatalogStorePruningTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AgentEventBusDomainEventsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AgentEventBusRateLimitTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AppProfileStoreShortcutsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/JSONLHandoffLedgerStoreTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/ModelDailyQuotaStoreTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/PersistenceStoresAndArtifactsTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
---
# EngineSandbox — Persistence

Crash-safe ~/.mcp-coop/ storage layer for append-only JSONL session/telemetry ledgers, SHA-256 large blobs, 0o600 quarantined artifacts, and JSON catalogs.

## 1. Architectural Role
- Persists per-agent JSONL event histories (offloading payloads > 64 KB into content-addressed blobs), per-session `#H-N` handoff ledgers (`JSONLHandoffLedgerStore` offloading bodies > 32 KB into `SessionBlobStore`), dual session/global token telemetry ledgers, persistent UTC daily RPD counters (`ModelDailyQuotaStore`), and project/model/agent catalogs.
- Enforces Zero-Trust artifact quarantine (0o600 permissions, lstat symlink rejection, secret redaction, 10 MB ceiling) and nonisolated `AgentEventBus` pub-sub.

## 2. Hard Invariants & Boundaries
- Uses actor isolation or `MutexBox` (never `NSLock` or main-actor locks), separates in-memory quota state locks from serialized 0o600 disk writes so concurrent reads never block on I/O, and delegates all API keys/tokens to Keychain contracts.
- `JSONLHandoffLedgerStore` enforces `0o600` file permissions, explicit `sessionID` attribution, SHA-256 verification on blob hydration, and deterministic turn-level truncation on Undo.

## 3. State & Data Rules
- Owns durable on-disk state under ~/.mcp-coop/ and dual-channel `AsyncStream` subscriptions in `AgentEventBus` that deliver unbounded control/audit events alongside bounded `.turnDelta` ring buffers in monotonic sequence order.

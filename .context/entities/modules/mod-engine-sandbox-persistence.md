---
id: "mod:engine-sandbox.persistence"
entityType: "Module"
title: "EngineSandbox — Persistence"
summary: "Crash-safe ~/.mcp-coop/ storage layer for append-only JSONL session/telemetry ledgers, SHA-256 large blobs, 0o600 quarantined artifacts, and JSON catalogs."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-27"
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
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AgentEventBusDomainEventsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/AgentEventBusRateLimitTests.swift"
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
- Persists per-agent JSONL event histories (offloading payloads > 64 KB into content-addressed blobs), dual session/global token telemetry ledgers, persistent UTC daily RPD counters (ModelDailyQuotaStore under ~/.mcp-coop/telemetry/daily-model-quotas.json with 00:00 UTC rollover), and project/model/agent catalogs.
- Enforces Zero-Trust artifact quarantine (0o600 permissions, lstat symlink rejection, secret redaction, 10 MB ceiling) and nonisolated AgentEventBus pub-sub.

## 2. Hard Invariants & Boundaries
- Uses actor isolation or MutexBox (never NSLock or main-actor locks), separates in-memory quota state locks from serialized 0o600 disk writes so concurrent reads never block on I/O, and delegates all API keys/tokens to Keychain contracts.

## 3. State & Data Rules
- Owns durable on-disk state under ~/.mcp-coop/ and dual-channel `AsyncStream` subscriptions in `AgentEventBus` that deliver unbounded control/audit events alongside bounded `.turnDelta` ring buffers in monotonic sequence order.

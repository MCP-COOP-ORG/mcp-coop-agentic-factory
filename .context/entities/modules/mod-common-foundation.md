---
id: "mod:common-foundation"
entityType: "Module"
title: "Common Foundation"
summary: "Domain-agnostic nonisolated utilities for Mutex concurrency, single-flight coalescing, SHA-256 canonical digests, and pure metric formatters."
layer: "Domain"
status: "active"
updated_at: "2026-11-30"
unit: "CommonFoundation"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["concurrency-primitives", "sha256-digest", "metric-formatters"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/CommonFoundation/Concurrency/CoalescingGate.swift"
  - "Packages/AgenticFactoryKit/Sources/CommonFoundation/Concurrency/MutexBox.swift"
  - "Packages/AgenticFactoryKit/Sources/CommonFoundation/Crypto/SHA256Digest.swift"
  - "Packages/AgenticFactoryKit/Sources/CommonFoundation/Formatting/MetricFormatters.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/CommonFoundationTests/ConcurrencyPrimitivesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/CommonFoundationTests/CryptoAndFormattingTests.swift"
relations: []
---
# Common Foundation

Domain-agnostic nonisolated utilities for Mutex concurrency, single-flight coalescing, SHA-256 canonical digests, and pure metric formatters.

## 1. Architectural Role
- Provides `Synchronization.Mutex` wrappers (`MutexBox`, `AtomicCounter`), `CoalescingGate` single-flight async deduplication with cooperative per-waiter cancellation and automatic task teardown when all waiters disconnect, CryptoKit `SHA256Digest` (for `String`, `Data`, and streamed files), and pure `MetricFormatters`.
- Serves as the lowest-level dependency shared across `Domain` and headless engine targets.

## 2. Hard Invariants & Boundaries
- Compiles strictly `nonisolated` with `.strictMemorySafety()` (`SE-0458`); imports only `Foundation`, `Synchronization`, and `CryptoKit`, forbidding `NSLock`, semaphores, `@unchecked Sendable`, and unmanaged detached tasks.
- Contains zero business entities, keychain policies, `Bundle.main` / `AppStrings` lookups, or filesystem configuration paths.

## 3. State & Data Rules
- Exposes stateless `Sendable` formatting/hashing helpers and mutex-guarded synchronization primitives safe from any execution context.

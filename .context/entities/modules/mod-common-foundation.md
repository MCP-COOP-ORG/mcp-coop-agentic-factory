---
id: "mod:common-foundation"
entityType: "Module"
title: "Common Foundation"
summary: "Domain-agnostic nonisolated utilities for Mutex concurrency, single-flight coalescing, SHA-256 canonical digests, and pure metric formatters."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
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
- Provides Synchronization.Mutex wrappers (MutexBox, AtomicCounter), CoalescingGate single-flight deduplication, CryptoKit SHA-256 hashing, and locale-explicit byte/token/duration/ISO-8601 formatters.
- Serves as the lowest-level dependency shared across Domain and headless Engine targets.

## 2. Hard Invariants & Boundaries
- Imports only Foundation, Synchronization, and CryptoKit; forbids legacy NSLock, semaphores, @unchecked Sendable workarounds, and detached unstructured tasks.
- Contains zero business entities, keychain policies, UI localization bundles, or filesystem configuration paths.

## 3. State & Data Rules
- Exposes stateless Sendable value helpers and lock-free/mutex-guarded synchronization primitives safe from any execution context.

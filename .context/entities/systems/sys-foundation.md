---
id: "sys:foundation"
entityType: "System"
title: "Foundation System"
summary: "Innermost nonisolated layer housing concurrency/crypto/formatting utilities, pure Sendable domain models, typed errors, and service contracts."
layer: "Domain"
status: "active"
updated_at: "2026-11-30"
tags: ["domain-core", "clean-contracts", "value-semantics"]
relations:
  - type: "CONTAINS"
    target: "[[mod-common-foundation]]"
  - type: "CONTAINS"
    target: "[[mod-domain]]"
---
# Foundation System

Innermost nonisolated layer housing concurrency/crypto/formatting utilities, pure Sendable domain models, typed errors, and service contracts.

## 1. Architectural Role
- Defines the shared domain vocabulary, AAIF OpenSandbox `SandboxRuntimePort` and action-port contracts, and low-level `MutexBox`, `CoalescingGate`, `SHA256Digest`, and `MetricFormatters` primitives consumed by both headless engines and UI modules.
- Decouples execution backends from presentation targets so both sides compile in parallel against stable protocols and `Sendable` struct witnesses.

## 2. Hard Invariants & Boundaries
- Compiles strictly `nonisolated` with `.strictMemorySafety()` (`SE-0458`) and zero UI framework, platform keychain, network socket, or process-spawning dependencies.
- Exposes `package`-scoped types only; zero `public` symbols, untyped `any Error` throws, or localization resource lookups are permitted.

## 3. State & Data Rules
- All domain entities, value objects, and typed `DomainErrorDescribable` errors are immutable `Sendable` structures safe to pass across actor boundaries without copying mutable state.

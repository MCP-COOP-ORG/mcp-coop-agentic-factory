---
id: "mod:common-foundation"
entityType: "Module"
title: "Common Foundation"
summary: "Common Foundation module within build unit CommonFoundation (4 source files)."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
unit: "CommonFoundation"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["common-foundation"]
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

Common Foundation module within build unit CommonFoundation (4 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

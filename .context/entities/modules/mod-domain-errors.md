---
id: "mod:domain.errors"
entityType: "Module"
title: "Domain — Errors"
summary: "Exhaustive Sendable domain error enums and diagnostic descriptors for sandbox, tool validation, browser policy, harness dataset, voice, and LLM faults."
layer: "Domain"
status: "active"
updated_at: "2026-11-19"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["typed-errors", "diagnostic-codes", "fault-taxonomy"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/AgentArtifactSecurityWarning.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/AgentToolValidationError.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/BrowserSandboxError.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/DomainErrorDescribable.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/LLMRuntimeError.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/SandboxExecutionError.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/SystemHarnessDatasetLoaderError.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Errors/VoiceInputFailureReason.swift"
test_files: []
relations: []
---
# Domain — Errors

Exhaustive Sendable domain error enums and diagnostic descriptors for sandbox, tool validation, browser policy, harness dataset, voice, and LLM faults.

## 1. Architectural Role
- Models structured failure reasons across quarantined artifacts, ReAct tool decoding, Split-Horizon browser guards, LLM failover classification, Seatbelt/Micro-VM execution, and voice dictation.
- Provides failover-eligibility flags and machine-readable metadata without coupling headless layers to localized strings.

## 2. Hard Invariants & Boundaries
- Zero existential any Error boxing where typed errors apply, and zero AppStrings or UI framework imports.
- Human-readable EN/RU translation of these error cases happens exclusively inside DesignSystem/Localization.

## 3. State & Data Rules
- Pure Equatable and Sendable error value payloads carrying structured context fields.

---
id: "mod:domain.contracts"
entityType: "Module"
title: "Domain — Contracts"
summary: "Sendable service protocols and struct-witness contracts decoupling runtime, sandbox, MCP, harness, context, speech, and OS adapters."
layer: "Domain"
status: "active"
updated_at: "2026-11-27"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["service-contracts", "port-protocols", "dependency-inversion"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/AgentToolContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/AtMentionRuntimeContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/BrowserSandboxContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/MCPRuntimeContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/ModelDailyQuotaContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/ProfilePreferencesContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/RuntimeGitAndDiffContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/RuntimeLLMAndHarnessContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/RuntimeSandboxAndHookContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/RuntimeStorageContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/SandboxRuntimeContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/SessionTelemetryContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/SlashCommandRuntimeContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/SpeechTranscribing.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/SystemHarnessContracts.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Contracts/WorkspaceSystemContracts.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
---
# Domain — Contracts

Sendable service protocols and struct-witness contracts decoupling runtime, sandbox, MCP, harness, context, speech, and OS adapters.

## 1. Architectural Role
- Declares pure async/Sendable interfaces for tool dispatch, @-mention and slash catalogs, hardened browser sessions, MCP pooling/keychain, telemetry ledgers, persistent UTC daily RPD quota storage (ModelDailyQuotaStoring), speech dictation, and workspace OS integration.
- Enables parallel compilation of Engine* and Feature* targets plus deterministic mock injection in hostless unit tests.

## 2. Hard Invariants & Boundaries
- Forbids concrete tool executors, JSON-RPC wire codecs, WebKit/AppKit/Security imports, and main-actor lock-in on background storage protocols.
- Never references localized UI copy (AppStrings) or persistence file paths.

## 3. State & Data Rules
- Transfers only immutable Sendable request/outcome DTOs and async event streams across module boundaries.

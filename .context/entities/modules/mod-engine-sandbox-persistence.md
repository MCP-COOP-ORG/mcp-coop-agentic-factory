---
id: "mod:engine-sandbox.persistence"
entityType: "Module"
title: "EngineSandbox — Persistence"
summary: "EngineSandbox — Persistence module within build unit EngineSandbox (10 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["persistence"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentCatalogStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentEventBus.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AppProfileStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLSessionEventStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLTelemetryStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/ModelCatalogStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/ProjectConfigStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionArtifactStore+PromptAttachments.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionArtifactStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionBlobStore.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/PersistenceStoresAndArtifactsTests.swift"
relations: []
---
# EngineSandbox — Persistence

EngineSandbox — Persistence module within build unit EngineSandbox (10 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

---
id: "module:domain"
entityType: "Module"
title: "Pure Business Domain Layer"
layer: "Domain"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swift", "domain", "clean-architecture"]
source_files:
  - "agentic-factory/Domain/Models/InspectorDomainModels.swift"
  - "agentic-factory/Domain/Models/AgentLogModels.swift"
  - "agentic-factory/Domain/Models/AgentChangeModels.swift"
  - "agentic-factory/Domain/Models/AgentOutputMessage.swift"
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Domain` (`module:domain`)

## Responsibility
Innermost ring of Clean Architecture (`agentic-factory/Domain/Models`). Reserved for pure business entities (`AgentLogEntry`, `AgentChangedFileItem`, `AgentChangeDirectoryGroup`, `AgentOutputMessage`, `InspectorCriterionAssociable`, `AgentArtifactKind`), repository interfaces, and domain use cases.

## Strict Boundary Invariants
* **Zero UI Coupling:** Files inside `Domain/` MUST ONLY import `Foundation` (never `SwiftUI` or `AppKit`).
* **Dependency Rule:** `Features` depend on `Domain`; `Domain` depends on nothing outside standard library / `Foundation`.

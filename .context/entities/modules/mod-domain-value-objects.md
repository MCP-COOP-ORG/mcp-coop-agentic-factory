---
id: "mod:domain.value-objects"
entityType: "Module"
title: "Domain — Value Objects"
summary: "Domain — Value Objects module within build unit Domain (32 source files)."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["value-objects"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentActorTag.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentCacheAnalyticsModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentCognitiveToolModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentDiffLineStat.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentDiffPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentHookEventKind.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentTelemetryRecords.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentTelemetryTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentToolSchemaModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AgentToolTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AnchoredMyersDiff.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AppProfilePreferences.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/BrowserHandoffModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ComposerTriggerScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationContentParser.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationStepModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileAccessories.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMDecisionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMValueObjects.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LocalPermissionDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/MCPToolAnnotationHints.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/RuntimeDiagnosticCode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SessionBlobReference.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ShadowExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SpeechTranscriptionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SubagentLifecycleState.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SwiftASTDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TechStackDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceBottomInputMode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceCapability.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DomainTests/SystemHarnessTests.swift"
relations:
  - type: "USES"
    target: "[[mod-common-foundation]]"
---
# Domain — Value Objects

Domain — Value Objects module within build unit Domain (32 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

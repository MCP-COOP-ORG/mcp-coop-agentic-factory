---
id: "mod:domain.value-objects"
entityType: "Module"
title: "Domain — Value Objects"
summary: "Immutable Sendable value types modeling cognitive graph transitions, tool JSON schemas, unified diffs, Anchored Myers diffing, and token telemetry."
layer: "Domain"
status: "active"
updated_at: "2026-11-24"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["value-objects", "cognitive-models", "unified-diff"]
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
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/BrowserViewportAndTelemetryModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ChatAnchorRailModel.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ComposerTriggerScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ContextGraphMissionMapModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ContextGraphProjectionEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationContentParser.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationStepModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/HarnessControlDeckModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/HarnessDeckOrderAndProjectionEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileAccessories.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMDecisionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMModelTelemetryMetadata.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMProviderRateLimitSnapshot.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMValueObjects.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LocalPermissionDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/MCPToolAnnotationHints.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/PipelineMissionControlModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/RuntimeDiagnosticCode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxSecurityPolicies.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxSecurityTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SessionBlobReference.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ShadowExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SpeechTranscriptionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SubagentLifecycleState.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SwiftASTDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TechStackDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryModelOrderEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryObservatoryAnalyticsModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryObservatoryModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryObservatoryProjectionEngine+Analytics.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryObservatoryProjectionEngine+Models.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TelemetryObservatoryProjectionEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceBottomInputMode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceCapability.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DomainTests/PipelineMissionControlModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/SystemHarnessTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/TelemetryObservatoryProjectionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ZeroTrustSandboxPoliciesTests.swift"
relations:
  - type: "USES"
    target: "[[mod-common-foundation]]"
---
# Domain — Value Objects

Immutable Sendable value types modeling cognitive graph transitions, tool JSON schemas, unified diffs, Anchored Myers diffing, and token telemetry.

## 1. Architectural Role
- Defines structural types for [THK]/[DEC]/[EXC] routing, 5-contour KV-cache analytics, ReAct tool schemas, lifecycle hook events, Patience-anchored Myers diff computation, and user profile preferences.
- Supplies deterministic formatting tokens and structural comparison primitives shared across runtime and inspector stores.

## 2. Hard Invariants & Boundaries
- Strictly stateless Equatable/Hashable/Sendable value types; forbids actors, mutable caches, subprocess calls, or TextKit/UI dependencies.

## 3. State & Data Rules
- Transforms pure input buffers and step metrics into immutable diff hunks, cache keys, and telemetry snapshots.

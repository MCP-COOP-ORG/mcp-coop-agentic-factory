---
id: "mod:domain.value-objects"
entityType: "Module"
title: "Domain — Value Objects"
summary: "Immutable Sendable value types modeling cognitive graph transitions, tool JSON schemas, unified diffs, Anchored Myers diffing, and token telemetry."
layer: "Domain"
status: "active"
updated_at: "2026-12-12"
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
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AppShortcutCommandRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/AppUpdateModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/BrowserHandoffModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/BrowserViewportAndTelemetryModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ComposerTriggerScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ContextGraphMissionMapModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ContextSteeringScope.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationContentParser+LineDiff.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationContentParser.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ConversationStepModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/DiffIntentModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/HarnessControlDeckModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/HarnessDeckOrderAndProjectionEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileAccessories.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/InfoTileTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/KeyboardShortcutConfiguration.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMDecisionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMModelTelemetryMetadata.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMProviderRateLimitSnapshot.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LLMValueObjects.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/LocalPermissionDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/MCPToolAnnotationHints.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/RuntimeDiagnosticCode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/RuntimeDomainEvent.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxSecurityPolicies.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SandboxSecurityTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SessionBlobReference.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/ShadowExecutionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SpeculativeRaceModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SpeechTranscriptionModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SubagentLifecycleState.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/SwiftASTDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/TechStackDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceBottomInputMode.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/ValueObjects/WorkspaceCapability.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DomainTests/AppUpdateModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/KeyboardShortcutConfigurationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ModelTelemetryAndQuotaTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/SystemHarnessTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ZeroTrustSandboxPoliciesTests.swift"
relations:
  - type: "USES"
    target: "[[mod-common-foundation]]"
---
# Domain — Value Objects

Immutable Sendable value types modeling cognitive graph transitions, tool JSON schemas, unified diffs, Anchored Myers diffing, and token telemetry.

## 1. Architectural Role
- Defines structural types for `Thinking`/`Decision`/`Execution` routing, 5-contour KV-cache analytics, ReAct tool schemas, lifecycle hook events, Patience-anchored Myers diffing, Zero-Trust sandbox policies/quotas (`SandboxResourceQuota`, `WorkspaceCapability`, `SessionBlobReference`), visual steering boundaries (`ContextSteeringScope`, `ContextNodeAccessMode` with deterministic `frozen > readOnly > writable` precedence, canonical path deduplication, and tail `<mission_steering_scope>` XML), intent-linked diff review (`DiffArchitecturalImpact`, `DiffFileAttribution`, `DiffIntentMetadata`, `DiffHunkRejectionFeedback`), browser viewport/telemetry (`BrowserViewportPreset`, `BrowserPageTelemetrySnapshot`), customizable keyboard shortcuts (`AppShortcutCategory`, `AppShortcutCommandID` 40-command registry across 5 categories, `KeyboardShortcutConfiguration`, `KeyboardShortcutChord`, `KeyboardShortcutValidationIssue` with extended macOS reserved-key protection and conflict detection), and user profile preferences.
- Supplies deterministic formatting tokens, structured Markdown block parsing (`ConversationContentParser`: headings, paragraphs, lists, blockquotes, thematic breaks, code fences), LCS line-diff statistics (`ConversationContentParser+LineDiff`), and structural comparison primitives shared across runtime and inspector stores.

## 2. Hard Invariants & Boundaries
- Strictly stateless Equatable/Hashable/Sendable value types; forbids actors, mutable caches, subprocess calls, or TextKit/UI dependencies.

## 3. State & Data Rules
- Transforms pure input buffers and step metrics into immutable diff hunks, cache keys, and telemetry snapshots.

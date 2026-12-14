---
id: "mod:domain.entities"
entityType: "Module"
title: "Domain — Entities"
summary: "Pure Sendable domain entities, recursive agent/handoff models, Context Graph v3.0 ontology, session/manifest models, and security policies."
layer: "Domain"
status: "active"
updated_at: "2026-12-11"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["domain-ontology", "value-entities", "session-models"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentArtifactModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentChangeDirectoryTree.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentChangeItem.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentFileDiffDocument+Expansion.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentFileDiffDocument.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentHookModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentLogModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentManifestDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentSessionEvent+Coding.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentSessionEvent.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentSessionManifest.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AgentWorkflowGraphModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AmbientRoutineModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/AtMentionDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/BrowserSandboxEntities.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ChatConveyorModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ContextGraphDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ContextGraphSnapshot.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ConversationMessage.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/EvalGoldenCaseModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/EvalJudgeAndSafetyModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/EvalReportModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ExternalIDEModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/FeedbackModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/HandoffBlackboardModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/HarnessCatalogSnapshot.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/HarnessEntityDescriptor.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/HarnessTokensAndScope.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/InfoTileEntities.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/InspectorDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/LLMChatEntities.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/LLMDecisionsEntities.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/LLMModelCatalogConfiguration.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/LLMProviderModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/MCPConnectorDomainModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ModelReadinessModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ProjectLessonRecord.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ProjectResourceConfig.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/ProtectedPathPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/SlashCommandDescriptor.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/SlashCommandPayloads.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/SquadPlanningModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/SubagentContextSlice.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/SubagentOrchestrationModels.swift"
  - "Packages/AgenticFactoryKit/Sources/Domain/Entities/WorkspaceAuthority.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ActivityLogModelsAndManifestTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/AgentWorkflowGraphModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/CatalogsAndRoutingTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ChatConveyorModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ChatTimelineDomainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ContextSteeringScopeTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/DiffAndChangeTreeTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/EvalDomainModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/EvalJudgeAndSafetyModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/HarnessCatalogMCPOverrideTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/HarnessControlDeckTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/LessonWriteAdmissionPolicyTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ModelReadinessModelsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ParsersAndTriggersTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/ProtectedPathHardeningTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/SecurityAndAuthorityTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/SessionAndToolContractsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DomainTests/UnifiedAgentAndHandoffModelsTests.swift"
relations:
  - type: "USES"
    target: "[[mod-common-foundation]]"
---
# Domain — Entities

Owns pure `Sendable` value entities shared across all headless engines, reactive stores, and feature modules.

## 1. Architectural Role
- Defines session, conversation, LLM provider, MCP connector, harness catalog, `@`-mention, slash-command, and workspace authority models.
- Models the unified recursive agent hierarchy (`AgentInstanceID`, `AgentInstanceDescriptor` with `parentAgentID` and `depth`, `SystemHarnessSessionPreset`, `SystemHarnessAgentRoleSpec`, `SubagentContextSlice`), deterministic role-workflow graphs (`AgentWorkflowDefinition`, `WorkflowPhaseSpec`, `WorkflowInputRequirement`, `WorkflowOutputRequirement`), project delegation depth (`ProjectResourceConfig.maxDelegationDepth`, default `1`), blackboard handoffs (`HandoffEnvelope`, `HandoffChipProjection`), and full-name cognitive stages (`think` / `decide` / `execute`).
- Declares the closed Context Graph `v3.0` ontology (`ContextEntityKind`, `ContextArchitectureLayer`, `ContextRelationKind` edge matrix, `ContextWorkspaceManifest`, `ContextModuleBoundaryPassport`, and `ContextGraphSnapshot`), plus episodic learning records (`ProjectLessonRecord`, `LessonSourceKind`, `LessonAdmissionStatus`) and pure deterministic `LessonWriteAdmissionPolicy` (whitespace normalization, `<= 280`-char guardrail cap, `SHA256Digest` deduplication, `64`-lesson project quota, forced `.pendingReview`).

## 2. Hard Invariants & Boundaries
- Zero imports from `Infrastructure`, `Presentation`, `Features`, or external SDKs (`Foundation` and `CommonFoundation` only).
- All cross-module entities are immutable `package` value types (`struct` / `enum`) conforming to `Sendable` and `Equatable`, with clean synthesized `Codable` (zero legacy abbreviation or fallback decoders).

## 3. State & Data Rules
- `ContextGraphSnapshot.systemPromptIndexXMLBlock` enforces Stage-0 token discipline by projecting only `treeDepth <= 2` index, system, and top-level module nodes.
- Agent instances are identified solely by `AgentInstanceID` (`<roleSlug>-<ordinal>`) and carry `parentAgentID: nil` for the session root or a parent instance ID for recursive child agents.

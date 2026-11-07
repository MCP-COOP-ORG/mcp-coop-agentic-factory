---
id: "module:domain"
entityType: "Module"
title: "Pure Business Domain Layer"
layer: "Domain"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift", "domain", "clean-architecture", "llm", "changes", "worktree", "system-harness", "terminal"]
source_files:
  - "agentic-factory/Domain/Contracts/AgentToolContracts.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Domain/Contracts/SpeechTranscribing.swift"
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/SwiftASTDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/ContextGraphDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentHookModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentManifestDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Models/Runtime/HarnessDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/SandboxExecutionModels.swift"
  - "agentic-factory/Domain/Models/Runtime/WorkspaceAuthorityModels.swift"
  - "agentic-factory/Domain/Models/AgentActorModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Domain/Models/InspectorDomainModels.swift"
  - "agentic-factory/Domain/Models/InspectorSampleCatalogs.swift"
  - "agentic-factory/Domain/Models/AgentLogModels.swift"
  - "agentic-factory/Domain/Models/AgentChangeModels.swift"
  - "agentic-factory/Domain/Models/AgentFileDiffModels.swift"
  - "agentic-factory/Domain/Models/ExternalIDEModels.swift"
  - "agentic-factory/Domain/Models/AgentArtifactModels.swift"
  - "agentic-factory/Domain/Models/ConversationMessageModels.swift"
  - "agentic-factory/Domain/Models/ConversationContentParser.swift"
  - "agentic-factory/Domain/Models/SpeechTranscriptionModels.swift"
  - "agentic-factory/Domain/Models/WorkspaceBottomInputMode.swift"
relations:
  - type: "EXPOSES"
    target: "contract:workspace.integrated-terminal"
  - type: "EXPOSES"
    target: "contract:workspace.agent-output-timeline"
  - type: "EXPOSES"
    target: "contract:runtime.sandbox"
  - type: "EXPOSES"
    target: "contract:inspector.changes-worktree"
  - type: "EXPOSES"
    target: "contract:inspector.artifacts-context"
  - type: "EXPOSES"
    target: "contract:runtime.harness-discovery"
  - type: "EXPOSES"
    target: "contract:runtime.context-graph"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: `Domain` (`module:domain`)

## Responsibility
Innermost ring of Clean Architecture (`agentic-factory/Domain/Models` and `agentic-factory/Domain/Contracts`). Reserved for pure business entities (`AgentActorTag`, `WorkspaceAuthority`, `WorkspaceIsolationMode`, `WorkspaceCheckoutContext`, `ProtectedPathPolicy`, `ProjectResourceConfig`, `SandboxCommandSpec`, `SandboxExecutionResult`, `SandboxExecutionError`, `AgentHookDescriptor`, `AgentHookPayload`, `AgentHookDecision`, `AgentSessionEvent`, `SessionBlobReference`, `SubagentContextSlice`, `AgentSessionManifest`, `InfoTileSyntaxTokens`, `InfoTilePinMode`, `InfoTileTopAccessory`, `InfoTileBottomAccessory`, `InfoTileTagItem`, `InfoTilePresentable`, `InfoTileEntity`, `InfoTileListState`, `AgentLogEntry`, `AgentDiffLineStat`, `AgentChangedFileItem`, `AgentChangeDirectoryGroup`, `PromptContextAttachmentMode`, `AgentArtifactSecurityWarning`, `AgentArtifactClassificationTokens`, `AgentArtifactKind`, `AgentArtifactItem`, `AgentArtifactCategoryGroup`, `ConversationMessage`, `ConversationProcessKind`, `ConversationStepExecutionStatus`, `ConversationAgentStepItem`, `ConversationUndoConfirmationState`, `ConversationMarkdownBlock`, `ConversationContentParser`, `SpeechTranscriptionState`, `InspectorCriterionAssociable`, `InspectorRuntimeSyncableItem`, `InspectorFileNamedItem`, `InspectorFileSyntaxTokens`) and domain contracts (`RuntimeContracts` [`ScratchWorkspaceProviding`, `ProjectConfigStoring`, `WorkspaceBoundaryValidating`, `WorkspaceSnapshotting`, `WorkspaceChangeSecurityWarning`, `WorkspaceChangesScanResult`, `WorkspaceChangesScanning`, `SessionArtifactIngestResult`, `SessionArtifactStoring`, `SandboxExecuting`, `AgentHookDispatching`, `SessionEventStoring`, `KnowledgeBaseIndexingSink`], `SpeechTranscribing`).

## Strict Boundary Invariants
* **Zero UI Coupling:** Files inside `Domain/` MUST ONLY import `Foundation` (never `SwiftUI` or `AppKit`).
* **Dependency Rule:** `Features` and `Core` depend on `Domain`; `Domain` depends on nothing outside standard library / `Foundation`.

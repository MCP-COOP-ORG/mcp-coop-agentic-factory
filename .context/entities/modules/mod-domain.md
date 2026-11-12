---
id: "module:domain"
entityType: "Module"
title: "Pure Business Domain Layer"
layer: "Domain"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-12"
superseded_by: null
tags: ["domain-entities", "runtime-contracts", "value-objects", "event-models", "ast-models", "tool-contracts"]
source_files:
  - "agentic-factory/Domain/Contracts/AgentToolContracts.swift"
  - "agentic-factory/Domain/Contracts/AtMentionRuntimeContracts.swift"
  - "agentic-factory/Domain/Contracts/MCPRuntimeContracts.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Domain/Contracts/SessionTelemetryContracts.swift"
  - "agentic-factory/Domain/Contracts/SlashCommandRuntimeContracts.swift"
  - "agentic-factory/Domain/Contracts/SpeechTranscribing.swift"
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/SwiftASTDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/TechStackDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/ContextGraphDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/MCP/MCPConnectorDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AtMentions/AtMentionDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ComposerTriggerScanner.swift"
  - "agentic-factory/Domain/Models/Runtime/SlashCommands/SlashCommandDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Telemetry/AgentTelemetryDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentCognitiveToolDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentHookModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentManifestDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/SubagentOrchestrationModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Models/Runtime/HarnessDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMDecisionsDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelCatalogConfiguration.swift"
  - "agentic-factory/Domain/Models/Runtime/LocalPermissionDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ShadowExecutionModels.swift"
  - "agentic-factory/Domain/Models/Runtime/BrowserSandboxModels.swift"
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
    target: "contract:runtime.decisions-api"
  - type: "EXPOSES"
    target: "contract:runtime.hardened-browser"
  - type: "EXPOSES"
    target: "contract:runtime.microvm-shadow"
  - type: "EXPOSES"
    target: "contract:runtime.local-permissions"
  - type: "EXPOSES"
    target: "contract:runtime.at-mentions"
  - type: "EXPOSES"
    target: "contract:runtime.slash-commands"
  - type: "EXPOSES"
    target: "contract:runtime.agent-caching"
  - type: "EXPOSES"
    target: "contract:runtime.token-telemetry"
  - type: "EXPOSES"
    target: "contract:runtime.mcp-connectors"
  - type: "EXPOSES"
    target: "contract:runtime.cognitive-state-graph"
  - type: "EXPOSES"
    target: "contract:runtime.sandbox"
  - type: "EXPOSES"
    target: "contract:runtime.llm-models"
  - type: "EXPOSES"
    target: "contract:runtime.agent-manifest"
  - type: "EXPOSES"
    target: "contract:runtime.coding-tools-react"
  - type: "EXPOSES"
    target: "contract:runtime.system-harness"
  - type: "EXPOSES"
    target: "contract:runtime.harness-discovery"
  - type: "EXPOSES"
    target: "contract:runtime.context-graph"
  - type: "EXPOSES"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "EXPOSES"
    target: "contract:inspector.changes-worktree"
  - type: "EXPOSES"
    target: "contract:inspector.diff-viewer-ide"
  - type: "EXPOSES"
    target: "contract:inspector.artifacts-context"
  - type: "EXPOSES"
    target: "contract:workspace.agent-output-timeline"
  - type: "EXPOSES"
    target: "contract:workspace.integrated-terminal"
  - type: "EXPOSES"
    target: "contract:runtime.subagent-orchestration"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Pure Business Domain Layer (`module:domain`)

> Defines the innermost Clean Architecture layer containing pure `Sendable` value types, domain entities, and service protocol contracts with zero UI framework imports.

## 1. Architectural Responsibility
- Establishes the `Domain` layer as the single dependency root for both `Core` infrastructure services and `Features` presentation modules.
- Models immutable state for agent sessions, ReAct tool schemas, Context Graph nodes, Swift AST symbols, workspace info tiles, and inspector streams.
- Enforces strict boundary isolation: files in `Domain/` import only `Foundation` and never reference `SwiftUI`, `AppKit`, or persistence implementations.

## 2. Key Subsystems & Types
- **`RuntimeContracts`, `AgentToolContracts`, `SystemHarnessContracts` & `SpeechTranscribing`** — Protocol interfaces decoupling runtime, sandbox, tool execution, system harness, and speech services from consumers.
- **`ContextGraphDomainModels` & `SwiftASTDomainModels`** — Value types representing `.context/` nodes, edges, integrity issues, subgraph query results, and scanned Swift AST symbol descriptors.
- **`AgentToolDomainModels` & `AgentSessionEventModels`** — Schemas for the 6 coding tools, ReAct step updates, and append-only `JSONL` session event envelopes.
- **`AgentManifestDomainModels`, `HarnessDomainModels` & `LLMModelDomainModels`** — Models for AAIF agent manifests, discovered harness rules/skills/MCP/hooks, and `[THK]/[DEC]/[EXC]` LLM routing.
- **`WorkspaceAuthorityModels` & `SandboxExecutionModels`** — Value objects for `Scratch` vs `Project` authority, Git worktree isolation modes, and Seatbelt execution requests.
- **`InfoTileDomainModels` & `ConversationMessageModels`** — Models and state machines (`InfoTileListState`, `ConversationTurnItem`, `ConversationContentParser`) powering workspace tiles and timelines.
- **`AgentChangeModels`, `AgentFileDiffModels`, `AgentArtifactModels` & `AgentLogModels`** — Domain entities for changed files, unified diff hunks, quarantined artifacts, external IDEs, and actor-badged logs.
- **`SubagentOrchestrationModels`** — Declarative subagent squad roles, lifecycle states, delegation requests, touched file entries, and working context snapshots conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-decisions-api]], [[con-runtime-token-telemetry]], [[con-runtime-sandbox]], [[con-runtime-llm-models]], [[con-runtime-agent-manifest]], [[con-runtime-coding-tools-react]], [[con-runtime-system-harness]], [[con-runtime-harness-discovery]], [[con-runtime-context-graph]], [[con-session-workspace-inspector-persistence]], [[con-inspector-changes-worktree]], [[con-inspector-diff-viewer-ide]], [[con-inspector-artifacts-context]], [[con-agent-output-interactive-timeline]], [[con-workspace-integrated-terminal]], [[con-runtime-subagent-orchestration]]
- **Depends On:** None
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]

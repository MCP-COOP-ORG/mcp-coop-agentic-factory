---
id: "mod:engine-runtime.harness"
entityType: "Module"
title: "EngineRuntime — Harness"
summary: "Workspace and global harness scanner resolving rules, AAIF skills, SHA-256 hooks, slash commands, 7-contour @-mentions, /learn, and DLP-gated episodic project lessons."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["harness-discovery", "at-mentions", "skills-and-hooks"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionCatalogService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionContextResolver.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionPassportBuilders.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessHooksParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessLearningWriter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPConfigParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPConfigWriter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessPersistenceCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessRuleParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessSkillParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessSystemPromptBuilder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/BuiltInSessionStartHook.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/ExternalScriptHookRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/HookPipelineDispatcher.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/ProjectLessonMemoryStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/ProjectLessonSelector.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/SessionContextCompactionService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/SlashCommandCatalogService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/SlashCommandExecutionGate.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/SlashCommandInputParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/SlashCommandOutputExtractor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/SlashCommands/UITestSlashMockRuntimeSupport.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/WorkspaceHarnessCatalogAssembler.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/WorkspaceHarnessScanner.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/AtMentionsCatalogAndResolverTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HarnessLearningAndPromptBuilderTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HarnessPersistenceCoordinatorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SlashCommandsAndCompactionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/WorkspaceHarnessScannerAndParsersTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[mod-engine-context]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
---
# EngineRuntime — Harness

Workspace and global harness scanner resolving rules, AAIF skills, SHA-256 hooks, slash commands, 7-contour @-mentions, and /learn persistence.

## 1. Architectural Role
- Parses global (~/.mcp-coop/, ~/.agents/) and workspace (.agents/, .claude/) rules, SKILL.md frontmatter, hooks.json, and MCP server configs with secret placeholder escaping.
- Builds live 7-contour @-mention catalogs, resolves progressive XML context passports with Read-Cache warming, atomically writes /learn skills and rules, and manages project episodic memory (`ProjectLessonMemoryStore` over `~/.mcp-coop/memory/<project-hash>/lessons.jsonl` + `ProjectLessonSelector` rendering `<project_learned_guardrails>`).

## 2. Hard Invariants & Boundaries
- Catalog scanning reads metadata without mutating workspace files; /learn writes enforce slug sanitization and block local writes inside ephemeral Scratch sessions.
- `HarnessPersistenceCoordinator` persists Pipeline slot model chains strictly inside the active session `manifest.json` (`workspaceSnapshot.moduleChainsByAgent`) and never mutates global `models.json`.
- `ProjectLessonMemoryStore` scrubs secrets via `OutputDLPScrubber` and enforces `LessonWriteAdmissionPolicy` (forced `.pendingReview`, reviving `.dismissed` entries on re-proposal, `0o700`/`0o600`) before disk persistence; `ProjectLessonSelector` injects only `.active` lessons (max `6`, steering-prioritized) into tail `contextSupplement` without mutating `pinnedSystemPrompt`.
- Zero UI dependencies, raw secret persistence in JSON configs, or unverified external hook script execution.

## 3. State & Data Rules
- Produces immutable catalog snapshots, progressive XML mention payloads, and compiled system prompt sections.

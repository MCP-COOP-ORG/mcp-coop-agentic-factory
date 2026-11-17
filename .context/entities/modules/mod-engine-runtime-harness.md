---
id: "mod:engine-runtime.harness"
entityType: "Module"
title: "EngineRuntime — Harness"
summary: "EngineRuntime — Harness module within build unit EngineRuntime (22 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["harness"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionCatalogService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionContextResolver.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/AtMentions/AtMentionPassportBuilders.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessHooksParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessLearningWriter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPConfigParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPConfigWriter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessMCPParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessRuleParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessSkillParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/HarnessSystemPromptBuilder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/BuiltInSessionStartHook.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/ExternalScriptHookRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Harness/Hooks/HookPipelineDispatcher.swift"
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
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HookPipelineTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SlashCommandsAndCompactionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/WorkspaceHarnessScannerAndParsersTests.swift"
relations:
  - type: "USES"
    target: "[[mod-engine-context]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
---
# EngineRuntime — Harness

EngineRuntime — Harness module within build unit EngineRuntime (22 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

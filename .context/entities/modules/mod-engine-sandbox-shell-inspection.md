---
id: "mod:engine-sandbox.shell-inspection"
entityType: "Module"
title: "EngineSandbox — Shell Inspection"
summary: "Sub-millisecond deterministic O(N) shell command lexer and AST risk analyzer powering the four-tier local permission gate."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["shell-lexer", "risk-analysis", "permission-gate"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/ShellInspection/ShellCommandLexer+Escapes.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/ShellInspection/ShellCommandLexer.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer+PathAndWrappers.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer+Rules.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/NetworkAndShellInspectionTests.swift"
relations: []
---
# EngineSandbox — Shell Inspection

Sub-millisecond deterministic O(N) shell command lexer and AST risk analyzer powering the four-tier local permission gate.

## 1. Architectural Role
- Tokenizes quotes, escapes, pipelines, redirections, and subshells in a single regex-free pass and evaluates utility-specific mutation/escape risks (rm, git, chmod, env, xargs, subshells).
- Classifies commands prior to execution so safe read-only inspections pass without LLM round-trip latency.

## 2. Hard Invariants & Boundaries
- Purely lexical/structural static analysis: zero regular expressions, zero subprocess spawning, zero filesystem mutations, and zero network/LLM calls.

## 3. State & Data Rules
- Stateless value transformations mapping raw command strings to ShellCommandRiskAssessment verdicts.

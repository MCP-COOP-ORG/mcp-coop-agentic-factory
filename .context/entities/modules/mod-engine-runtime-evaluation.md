---
id: "mod:engine-runtime.evaluation"
entityType: "Module"
title: "EngineRuntime — Evaluation"
summary: "Role-specific LLM readiness probe service, probe prompt/schema catalog, and sanitized failure diagnostics for [THK], [DEC], and [EXC] slots."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-06"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["model-readiness", "llm-evaluation", "probe-runner"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalBaselineComparator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalExecutionRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalGoldenCaseStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalJudgeGrader.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalSafetySuiteRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalSecretRedactor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalTrajectoryGrader.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/ModelReadinessProbeCatalog.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/ModelReadinessProbeService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EvalGoldenCaseAndGradersTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EvalJudgeAndSafetyTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ModelReadinessProbeTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-model-readiness-probe]]"
  - type: "CONTAINS"
    target: "[[con-eval-golden-dataset-and-cli]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
---
# EngineRuntime — Evaluation

Role-specific LLM readiness probe service, probe prompt/schema catalog, and sanitized failure diagnostics for `[THK]`, `[DEC]`, and `[EXC]` slots.

## 1. Architectural Role
- Executes ordered, low-token capability probes (`connectivity`, `decisionRouting`, `toolSchemaCompliance`, `parallelToolCalling`, `structuredPlanning`) via `ModelReadinessProbeService` and `ModelReadinessProbeCatalog`.
- Persists secret-redacted local Golden Dataset cases in `EvalGoldenCaseStore` (`EvalSecretRedactor`), grades trajectories (`EvalTrajectoryGrader`), runs isolated verifications (`EvalExecutionRunner`), evaluates binary rubrics (`EvalJudgeGrader`), tests 4 indirect prompt-injection vectors (`EvalSafetySuiteRunner`), and computes baseline A/B diffs (`EvalBaselineComparator`).

## 2. Hard Invariants & Boundaries
- Compiles strictly `nonisolated` with zero UI imports, zero `AppStrings` dependencies, and zero synchronous disk/Keychain blocking on `@MainActor`.
- Enforces clamped per-step structured-concurrency timeouts (`1...30s`), cooperative `Task.checkCancellation()`, missing-key preflight without hitting the network, and API-key redaction in `diagnosticDetail`.

## 3. State & Data Rules
- Operates as a stateless `Sendable` struct emitting progressive `ModelReadinessProbeProgress` snapshots and aggregating the final `ModelReadinessPassport` for persistence by callers.

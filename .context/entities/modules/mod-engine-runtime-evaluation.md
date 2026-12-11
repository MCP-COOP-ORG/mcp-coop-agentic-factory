---
id: "mod:engine-runtime.evaluation"
entityType: "Module"
title: "EngineRuntime — Evaluation"
summary: "Role-specific model readiness probes, secret-redacted Golden Dataset store, trajectory/execution/judge/safety graders, offline A/B regression guard, and baseline persistence."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["model-readiness", "llm-evaluation", "probe-runner"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalBaselineComparator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalBaselinePersistenceStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalExecutionRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalGoldenCaseStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalJudgeGrader.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalLiveReplayRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalRuntimeSupport.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalSafetySuiteRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalSecretRedactor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/EvalTrajectoryGrader.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/HarnessRegressionGuardService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/ModelReadinessProbeCatalog.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/ModelReadinessProbeService+Steps.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/ModelReadinessProbeService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/Evaluation/SquadHandoffEvalCasesCatalog.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EvalGoldenCaseAndGradersTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EvalJudgeAndSafetyTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/EvalLiveReplayRunnerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/HarnessRegressionGuardTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/ModelReadinessProbeTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/SquadHandoffEvalCasesTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-model-readiness-probe]]"
  - type: "CONTAINS"
    target: "[[con-eval-golden-dataset-and-cli]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
---
# EngineRuntime — Evaluation

Role-specific model readiness probes, secret-redacted Golden Dataset store, trajectory/execution/judge/safety graders, and A/B baseline comparator.

## 1. Architectural Role
- Executes ordered, low-token capability probes (`connectivity`, `decisionRouting`, `toolSchemaCompliance`, `parallelToolCalling`, `structuredPlanning`) via `ModelReadinessProbeService` and `ModelReadinessProbeCatalog`.
- Persists secret-redacted local Golden Dataset cases in `EvalGoldenCaseStore` (`EvalSecretRedactor`), replays cases live against configured LLMs (`EvalLiveReplayRunner`), grades trajectories (`EvalTrajectoryGrader`), runs isolated verifications (`EvalExecutionRunner`), evaluates binary rubrics (`EvalJudgeGrader`), tests 4 indirect prompt-injection vectors (`EvalSafetySuiteRunner`), computes baseline A/B diffs (`EvalBaselineComparator`), and runs offline quick A/B regression checks (`HarnessRegressionGuardService`).

## 2. Hard Invariants & Boundaries
- Compiles strictly `nonisolated` with zero UI imports, zero `AppStrings` dependencies, and zero synchronous disk/Keychain blocking on `@MainActor`.
- Enforces clamped structured-concurrency timeouts (`1...30s` for readiness probes, `1...120s` for live replay) via `EvalRuntimeSupport`, cooperative `Task.checkCancellation()`, missing-key preflight without hitting the network, and API-key redaction in `diagnosticDetail`.

## 3. State & Data Rules
- `ModelReadinessProbeService` and the graders operate as stateless `Sendable` structs, while `actor EvalGoldenCaseStore` and `actor EvalBaselinePersistenceStore` serialize JSONL/JSON persistence under `~/.mcp-coop/evals/` (`0o700`/`0o600`, zero writes into project repos) using `EvalSecretRedactor` (`OutputDLPScrubber`).

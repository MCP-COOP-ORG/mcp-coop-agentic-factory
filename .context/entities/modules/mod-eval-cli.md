---
id: "mod:eval-cli"
entityType: "Module"
title: "Eval CLI"
summary: "Headless SwiftPM executable target running trajectory, golden, execution, judge, and safety evaluations via make eval without linking into App."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-06"
unit: "EvalCLI"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["eval-cli", "headless-evals", "regression-runner"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EvalCLI/EvalCLIFixtureModels.swift"
  - "Packages/AgenticFactoryKit/Sources/EvalCLI/EvalCLIMain.swift"
  - "Packages/AgenticFactoryKit/Sources/EvalCLI/EvalCLIReportFormatter.swift"
  - "Packages/AgenticFactoryKit/Sources/EvalCLI/EvalCLISuiteExecutors.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-engine-runtime]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-platform-services]]"
  - type: "USES"
    target: "[[con-eval-golden-dataset-and-cli]]"
---
# Eval CLI

Headless SwiftPM executable target (`EvalCLI`) running trajectory, golden, isolated execution, LLM-as-a-Judge, and indirect prompt-injection safety evaluations via `make eval` without linking into `App`.

## 1. Architectural Role
- Parses CLI flags (`--suite`, `--live`, `--model`, `--fixtures`, `--runs`, `--max-tasks`, `--max-tokens`, `--timeout`, `--judge`, `--allow-self-judge`, `--baseline`/`--compare-baseline`, `--output`, `--min-pass-rate`) in `EvalCLIMain` and delegates suite execution (`EvalCLISuiteExecutors`) to `EngineRuntime/Evaluation` (including live replay via `EvalLiveReplayRunner`, `ModelCatalogStore`, and `MacOSKeychainService`).
- Emits deterministic Markdown summary tables and `.iso8601` JSON `EvalRunReport` files via `EvalCLIReportFormatter` and `FileHandle.standardOutput` (zero `print`).

## 2. Hard Invariants & Boundaries
- Excluded from the `AgenticFactoryKit` library product so `App/` and `AppComposition` never link CLI code; strictly excluded from `make verify`.
- Enforces budget guards (`maxTasks`, `maxTokens`, `timeout`) and returns non-zero exit code on baseline `.regression` or `passAt1 < minPassRate`.

## 3. State & Data Rules
- Stateless CLI entrypoint reading JSONL/JSON fixture inputs and writing optional JSON report artifacts without mutating workspace source directories.

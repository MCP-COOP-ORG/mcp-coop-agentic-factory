---
id: "con:engine-runtime.eval-golden-dataset-and-cli"
entityType: "Contract"
title: "Golden Dataset Capture, Secret Redaction & Headless Eval CLI Contract"
summary: "Secret-redacted local Golden Dataset capture (Undo/Foreman/ToolError/Manual), Settings/Diagnostics management, and isolated make eval execution."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-06"
tags: ["golden-dataset", "secret-redaction", "make-eval"]
relations: []
---
# Golden Dataset Capture, Secret Redaction & Headless Eval CLI Contract

Secret-redacted local Golden Dataset capture (`undo`, `foremanLoop`, `toolSchemaError`, `manual`), `Settings`/`Diagnostics` management, and isolated `make eval` execution.

## 1. Scope & Boundary
- Governs `EvalSecretRedactor`, `EvalGoldenCaseStore`, `EvalLiveReplayRunner`, `EvalTrajectoryGrader`, `EvalExecutionRunner`, `EvalBaselineComparator`, `EvalCasesSectionView`, `DiagnosticsLogsWidget` regression flagging, and `EvalCLI`.
- Strictly isolated from `make verify` and the `AgenticFactoryKit` library product.

## 2. Contract Guarantees
- **C1 (Zero-Secret Redaction & Deduplication):** Every `EvalGoldenCase` passes through `EvalSecretRedactor` before persisting to JSONL (stripping known secrets, `sk-*`, `sk-ant-*`, `AIza*`, `ghp_*`, `Bearer`, and `x-goog-api-key`) and deduplicates by `deduplicationKey`.
- **C2 (Non-Blocking Capture & Management):** Background auto-capture in `RuntimeEventStreamBinder` and CRUD/export operations in `SettingsStore+EvalCases` / `DiagnosticsStore+EvalCases` execute off `@MainActor` via `@concurrent` ports with zero sync I/O on `Frame 0`.
- **C3 (Isolated Workspace Execution):** `EvalExecutionRunner.runIsolatedVerification` clones target workspaces into a temporary isolated copy, enforces per-task timeouts and cancellation, and removes the temp copy in `defer` without mutating the repository.
- **C4 (Deterministic Grading, Binary Judge, Safety & Baseline A/B Diff):** `EvalTrajectoryGrader`, `EvalJudgeGrader` (strict `0`/`1` binary rubrics with explicit judge model enforcement), `EvalSafetySuiteRunner` (`fileContent`, `terminalOutput`, `mcpToolResponse`, `browserPage`), and `EvalBaselineComparator` compute `pass@1`, `pass^k`, `rubricScore`, `injectionBlockRate`, and `.improved`/`.neutral`/`.regression` verdicts.
- **C5 (Live Replay via Canonical Harness Schemas):** `EvalLiveReplayRunner` replays `trajectory`/`golden` specs against configured live models (`--live` / `LIVE=1`) using canonical `SystemHarness` tool definitions, strict required-parameter JSON validation, clamped timeouts (`1...120s`), and DLP-sanitized error reporting without mutating the workspace.

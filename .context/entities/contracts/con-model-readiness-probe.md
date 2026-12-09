---
id: "con:engine-runtime.model-readiness-probe"
entityType: "Contract"
title: "Save-Gated Model Readiness Probe & Soft Gate Contract"
summary: "Role-specific capability probing on model save, significant-change triggering, soft-gate approval, and secret-free passport persistence."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-06"
tags: ["model-readiness", "soft-gate", "role-probes"]
relations: []
---
# Save-Gated Model Readiness Probe & Soft Gate Contract

Role-specific capability probing on model save, significant-change triggering, soft-gate approval, and secret-free passport persistence.

## 1. Scope & Boundary
- Governs the save-gated readiness check between `ModelEditorFormView`, `SettingsStore`, `LiveProjectsAndSettingsPorts+Evals`, and `ModelReadinessProbeService`.
- Keeps `make verify` and unit test suites 100% offline and deterministic; live network probes run strictly on explicit user Save actions in `FeatureSettings`.

## 2. Contract Guarantees
- **C1 (Role-Specific Probe Matrix):** `ModelReadinessProbeStepKind.steps(for:)` selects ordered checks per cognitive slot (`Thinking`: connectivity + structured planning; `Decision`: connectivity + Decisions API or closed-set fallback; `Execution`: connectivity + tool schema compliance + parallel tool calling).
- **C2 (Significant-Change Trigger):** `ModelReadinessProjection.requiresReadinessProbe` runs probes on new models or changes to `provider`, `modelIdentifier`, `recommendedTag`, or `apiKey`; cosmetic edits (`title`, `isDefault`, quotas, pricing) save immediately while preserving a valid `ModelReadinessPassport`.
- **C3 (Soft Gate & Cancellation Safety):** Failed or warning probes never permanently block saving (`Apply Anyway` persists the model with its `.failed`/`.warning` passport); cancelling during probing aborts in-flight tasks cleanly without losing form edits.
- **C4 (Zero-Secret & Non-Blocking Execution):** Probes execute off `@MainActor` via `@concurrent` helpers with per-step timeouts (`30s` default, clamped `1...30s`), short-circuit after connectivity failure, never debit RPD on local preflight failure, and redact secrets via `EvalSecretRedactor` in `diagnosticDetail`.

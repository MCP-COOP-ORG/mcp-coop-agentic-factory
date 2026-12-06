---
id: "flow:app.model-readiness-probe"
entityType: "Workflow"
title: "Save-Gated Model Readiness Probe Workflow"
summary: "End-to-end flow from Settings model save through @concurrent role-specific readiness probes to Soft Gate review and passport persistence."
layer: "Composition"
status: "active"
updated_at: "2026-12-06"
tags: ["model-readiness", "settings-flow", "soft-gate"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-feature-settings]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-evaluation]]"
  - type: "USES"
    target: "[[con-model-readiness-probe]]"
---
# Save-Gated Model Readiness Probe Workflow

End-to-end flow linking `ModelEditorFormView`, `ModelReadinessProjection`, `SettingsStore+ModelReadiness`, `LiveProjectsAndSettingsPorts+Evals`, and `ModelReadinessProbeService`.

## 1. Execution Pipeline
- **Step 1 (Trigger Classification in `FeatureSettings` -> `PresentationState`):** On `Save Model`, `ModelEditorFormView` calls `ModelReadinessProjection.requiresReadinessProbe`; cosmetic/metadata-only edits commit immediately, while new or significantly changed models enter `.probing` with form fields locked.
- **Step 2 (Off-Main-Actor Probing in `AppComposition` -> `EngineRuntime`):** `SettingsStore.runModelReadinessProbe` invokes `SettingsActionPort.runModelReadinessProbe`, whose `@concurrent` adapter runs `ModelReadinessProbeService.runProbe` and streams `ModelReadinessProbeProgress` updates back to `@MainActor`.
- **Step 3 (Soft-Gate Review & Persistence in `FeatureSettings`):** `ModelReadinessProbePanelView` renders per-step results and latency; the user chooses `Apply Model` / `Apply Anyway` (persisting `LLMModelDescriptor.readinessPassport` and API key), `Retry`, or `Cancel` (returning to `.editing` with draft preserved).

## 2. Behavioral & Failure Guarantees
- **G1 (Responsive UI & Clean Teardown):** All network I/O and timeouts execute off `@MainActor`; dismissing the editor cancels the active probe `Task` immediately.
- **G2 (Role-Scoped Passport Validity):** `ModelsCatalogSectionView` renders a readiness badge via `ModelReadinessProjection.validPassport(for:)`, invalidating stale passports whenever `recommendedTag` changes.

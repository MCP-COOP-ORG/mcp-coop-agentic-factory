---
id: "mod:feature-settings"
entityType: "Module"
title: "Feature Settings"
summary: "Unified two-column application preferences modal covering General runtime/sandbox, compact Appearance/IDE, customizable Shortcuts, inline Models and MCP Connectors catalogs, Eval A/B guard, per-project trust/egress/delegation/ambient routines, and scratch Conversations."
layer: "Features"
status: "active"
updated_at: "2026-12-14"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["preferences-ui", "model-catalog", "mcp-configuration"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-feature-settings-editors]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-feedback]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-models]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-sections]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-shared]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings-updates]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
  - type: "USES"
    target: "[[con-model-readiness-probe]]"
  - type: "USES"
    target: "[[con-eval-golden-dataset-and-cli]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "IMPLEMENTS"
    target: "[[con-sidebar-projects-and-conversations]]"
---
# Feature Settings

Unified two-column application preferences modal covering General runtime/sandbox, compact Appearance/IDE, inline Models and MCP Connectors catalogs, per-project trust/egress, and scratch Conversations.

## 1. Architectural Role
- Provides the unified two-column `SettingsModalWidget` inside `DSModalFrame(.extraLarge, scrollsContent: false)` with deep-link `SettingsSection` navigation (`General`, `Appearance`, `Shortcuts`, `Models`, `Connectors`, `Projects`, `Conversations`, and `evalCases` via `EvalCasesSectionView`).
- Embeds Zero-Trust Sandbox cards (`SettingsMicroVMCardView` 1-click kernel/OCI provisioning, `SettingsQuotasCardView`, `SettingsNetworkAndBrowserCardView`), strict single-open Models accordion (`ModelsCatalogSectionView` with readiness passport badges, top `+ Add Model` card, inline `ModelEditorFormView` + save-gated `ModelReadinessProbePanelView` Soft Gate, and collapsible `ModelMetadataEditorSectionView`), `MCPConnectorFormView`, `EvalCasesSectionView` (Golden Dataset + Quick A/B Guard & Baseline promotion), and `ProjectSettingsSectionView` (trust, `allowedNetworkDomains`, `maxDelegationDepth` `0...3` stepper, and opt-in `AmbientRoutinePolicy` drift check + cooldown).

## 2. Hard Invariants & Boundaries
- Consumes `SettingsStore`, `ProjectsStore`, `OrchestrationStore`, and `ModalRouter` via environment; forbids direct `UserDefaults`, Keychain, `NSOpenPanel`, `AppKit`, or `Engine*` imports.
- Enforces fail-closed sandbox UI gating: `Prefer Micro-VM` is disabled with an inline hint until `ociImageStatus == .ready`, while `Seatbelt Only` and `Auto-Hybrid` remain always selectable.

## 3. State & Data Rules
- Manages ephemeral local form drafts inside inline editors (auto-scrolling on edit/preset selection and resetting silently on tab switch or close) and commits validated mutations via store action ports.

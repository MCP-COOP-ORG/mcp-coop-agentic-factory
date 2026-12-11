---
id: "mod:feature-settings"
entityType: "Module"
title: "Feature Settings"
summary: "Unified two-column application preferences modal covering General runtime/sandbox, compact Appearance/IDE, inline Models and MCP Connectors catalogs, Eval A/B guard, per-project trust/egress/delegation/ambient routines, and scratch Conversations."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["preferences-ui", "model-catalog", "mcp-configuration"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/MCPConnectorFormView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelEditorFormView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelMetadataEditorSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelReadinessProbePanelView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Models/ModelsCatalogSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsMicroVMCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsNetworkAndBrowserCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsQuotasCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ConnectorsSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/EvalCasesSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/GeneralAppearanceSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ProjectSettingsSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/RuntimeSandboxSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/SettingsModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Shared/SettingsSharedComponents.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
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
- Provides the unified two-column `SettingsModalWidget` inside `DSModalFrame(.large, scrollsContent: false)` with deep-link `SettingsSection` navigation (`General`, `Appearance`, `Models`, `Connectors`, `Projects`, `Conversations`, and `evalCases` via `EvalCasesSectionView`).
- Embeds Zero-Trust Sandbox cards (`SettingsMicroVMCardView` 1-click kernel/OCI provisioning, `SettingsQuotasCardView`, `SettingsNetworkAndBrowserCardView`), strict single-open Models accordion (`ModelsCatalogSectionView` with readiness passport badges, top `+ Add Model` card, inline `ModelEditorFormView` + save-gated `ModelReadinessProbePanelView` Soft Gate, and collapsible `ModelMetadataEditorSectionView`), `MCPConnectorFormView`, `EvalCasesSectionView` (Golden Dataset + Quick A/B Guard & Baseline promotion), and `ProjectSettingsSectionView` (trust, `allowedNetworkDomains`, `maxDelegationDepth` `0...3` stepper, and opt-in `AmbientRoutinePolicy` drift check + cooldown).

## 2. Hard Invariants & Boundaries
- Consumes `SettingsStore`, `ProjectsStore`, `OrchestrationStore`, and `ModalRouter` via environment; forbids direct `UserDefaults`, Keychain, `NSOpenPanel`, `AppKit`, or `Engine*` imports.
- Enforces fail-closed sandbox UI gating: `Prefer Micro-VM` is disabled with an inline hint until `ociImageStatus == .ready`, while `Seatbelt Only` and `Auto-Hybrid` remain always selectable.

## 3. State & Data Rules
- Manages ephemeral local form drafts inside inline editors (auto-scrolling on edit/preset selection and resetting silently on tab switch or close) and commits validated mutations via store action ports.

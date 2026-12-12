---
id: "mod:feature-settings.sandbox"
entityType: "Module"
title: "FeatureSettings — Sandbox"
summary: "Zero-Trust Sandbox settings cards for MicroVM provisioning, resource quotas, egress domains, and browser policy."
layer: "Features"
status: "active"
updated_at: "2026-12-12"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["sandbox"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsMicroVMCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsNetworkAndBrowserCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sandbox/SettingsQuotasCardView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Sandbox

Sandbox and Zero-Trust configuration cards embedded in `RuntimeSandboxSectionView`.

## 1. Architectural Role
- Provides `SettingsMicroVMCardView`, `SettingsQuotasCardView`, and `SettingsNetworkAndBrowserCardView`.

## 2. Hard Invariants & Boundaries
- Pure SwiftUI; never displays or requests raw Keychain secrets and enforces fail-closed MicroVM readiness checks.

## 3. State & Data Rules
- Reads `SettingsStore` quotas, OCI status, and `ProjectSecurityPolicy` and dispatches updates via store ports.

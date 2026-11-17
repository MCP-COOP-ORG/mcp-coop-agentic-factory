---
id: "mod:feature-diagnostics"
entityType: "Module"
title: "Feature Diagnostics"
summary: "Feature Diagnostics module within build unit FeatureDiagnostics (4 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureDiagnostics"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["feature-diagnostics"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserTakeoverModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Shared/DiagnosticsSidebarScaffold.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Diagnostics

Feature Diagnostics module within build unit FeatureDiagnostics (4 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

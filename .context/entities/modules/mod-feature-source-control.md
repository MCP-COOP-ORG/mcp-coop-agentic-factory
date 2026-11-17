---
id: "mod:feature-source-control"
entityType: "Module"
title: "Feature Source Control"
summary: "Feature Source Control module within build unit FeatureSourceControl (5 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureSourceControl"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: ["STTextView"]
tags: ["feature-source-control"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/Changes/SourceControlChangesWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/Changes/WorkspaceCheckoutSelectorWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/MultiFileDiffViewerModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/STUnifiedDiffTextViewBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/ShadowDryRunReviewModalWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Source Control

Feature Source Control module within build unit FeatureSourceControl (5 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

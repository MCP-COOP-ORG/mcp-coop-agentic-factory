---
id: "sys:features"
entityType: "System"
title: "Features System"
summary: "7 isolated widgets: FeatureProjects, FeatureOrchestration, FeatureChat, FeatureTerminal, FeatureSourceControl, FeatureDiagnostics, FeatureSettings."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
tags: ["features-contour"]
relations:
  - type: "CONTAINS"
    target: "[[mod-feature-chat]]"
  - type: "CONTAINS"
    target: "[[mod-feature-diagnostics]]"
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration]]"
  - type: "CONTAINS"
    target: "[[mod-feature-projects]]"
  - type: "CONTAINS"
    target: "[[mod-feature-settings]]"
  - type: "CONTAINS"
    target: "[[mod-feature-source-control]]"
  - type: "CONTAINS"
    target: "[[mod-feature-terminal]]"
  - type: "USES"
    target: "[[sys-presentation]]"
---
# Features System

7 isolated widgets: FeatureProjects, FeatureOrchestration, FeatureChat, FeatureTerminal, FeatureSourceControl, FeatureDiagnostics, FeatureSettings.

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

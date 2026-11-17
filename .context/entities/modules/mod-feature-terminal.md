---
id: "mod:feature-terminal"
entityType: "Module"
title: "Feature Terminal"
summary: "Feature Terminal module within build unit FeatureTerminal (2 source files)."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
unit: "FeatureTerminal"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: ["SwiftTerm"]
tags: ["feature-terminal"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureTerminal/Pool/TerminalSessionPool.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureTerminal/Views/WorkspaceTerminalWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Terminal

Feature Terminal module within build unit FeatureTerminal (2 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

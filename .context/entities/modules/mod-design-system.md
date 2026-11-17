---
id: "mod:design-system"
entityType: "Module"
title: "Design System Hub"
summary: "Target hub for DesignSystem grouping 8 cohesive submodules."
layer: "Presentation"
status: "active"
updated_at: "2026-11-17"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["design-system-hub"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-design-system-accessibility]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-app-kit-bridges]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-gallery]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-localization]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-patterns]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-primitives]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-shell]]"
  - type: "CONTAINS"
    target: "[[mod-design-system-tokens]]"
---
# Design System Hub

Target hub for DesignSystem grouping 8 cohesive submodules.

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

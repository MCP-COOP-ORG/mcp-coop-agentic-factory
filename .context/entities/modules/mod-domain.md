---
id: "mod:domain"
entityType: "Module"
title: "Domain Hub"
summary: "Target hub for Domain grouping 4 cohesive submodules."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["domain-hub"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-domain-contracts]]"
  - type: "CONTAINS"
    target: "[[mod-domain-entities]]"
  - type: "CONTAINS"
    target: "[[mod-domain-errors]]"
  - type: "CONTAINS"
    target: "[[mod-domain-value-objects]]"
---
# Domain Hub

Target hub for Domain grouping 4 cohesive submodules.

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

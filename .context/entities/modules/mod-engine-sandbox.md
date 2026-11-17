---
id: "mod:engine-sandbox"
entityType: "Module"
title: "Engine Sandbox Hub"
summary: "Target hub for EngineSandbox grouping 7 cohesive submodules."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["engine-sandbox-hub"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-boundary]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-browser-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-micro-vm]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-network-guard]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-seatbelt]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-shell-inspection]]"
---
# Engine Sandbox Hub

Target hub for EngineSandbox grouping 7 cohesive submodules.

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

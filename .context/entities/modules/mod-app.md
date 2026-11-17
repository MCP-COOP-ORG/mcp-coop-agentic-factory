---
id: "mod:app"
entityType: "Module"
title: "App"
summary: "App module within build unit App (3 source files)."
layer: "Composition"
status: "active"
updated_at: "2026-11-17"
unit: "App"
execution: "main-actor"
visibility: "internal"
constraints: ["thin-entry-shell"]
allowed_deps: []
tags: ["app"]
source_files:
  - "App/Composition/AppBootstrapper.swift"
  - "App/Entry/AgenticFactoryApp.swift"
  - "App/Entry/AppRootView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-app-composition]]"
---
# App

App module within build unit App (3 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->

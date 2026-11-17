---
id: "mod:app"
entityType: "Module"
title: "App"
summary: "Thin executable entry target hosting @main AgenticFactoryApp, window scene sizing, bundle entitlements, and <=60-line AppRootView."
layer: "Composition"
status: "active"
updated_at: "2026-11-17"
unit: "App"
execution: "main-actor"
visibility: "internal"
constraints: ["thin-entry-shell"]
allowed_deps: []
tags: ["app-entry", "window-scene", "bundle-entitlements"]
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

Thin executable entry target hosting @main AgenticFactoryApp, window scene sizing, bundle entitlements, and <=60-line AppRootView.

## 1. Architectural Role
- Declares the macOS application entry point, Hardened Runtime / Virtualization entitlements, AppBootstrapper lifecycle holder, and 1200x760 root window scene.
- Delegates 100% of domain logic, service wiring, localization, and UI composition to AppComposition inside AgenticFactoryKit.

## 2. Hard Invariants & Boundaries
- AppRootView stays strictly <= 60 lines; forbids importing internal package targets (Engine*, PresentationState, DesignSystem, Feature*) directly.

## 3. State & Data Rules
- Holds only the single root AppEnvironmentContainer instance inside AppBootstrapper.

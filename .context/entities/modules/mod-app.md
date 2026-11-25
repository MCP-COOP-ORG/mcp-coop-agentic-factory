---
id: "mod:app"
entityType: "Module"
title: "App"
summary: "Thin executable entry target hosting @main AgenticFactoryApp, window scene sizing, bundle entitlements, and <=60-line AppRootView."
layer: "Composition"
status: "active"
updated_at: "2026-11-25"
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

Thin executable entry target hosting @main AgenticFactoryApp, window scene sizing, bundle entitlements, graceful termination hook, and <=60-line AppRootView.

## 1. Architectural Role
- Declares the macOS application entry point, Hardened Runtime / Virtualization entitlements, `AppBootstrapper` lifecycle holder, `1200x760` root window scene, and `NSApplication.willTerminateNotification` cascade shutdown trigger.
- Delegates `100%` of domain logic, service wiring, localization, and UI composition to `mod-app-composition` inside `AgenticFactoryKit`.

## 2. Hard Invariants & Boundaries
- `AppRootView` stays strictly `<= 60` lines; forbids importing internal package targets (`Engine*`, `PresentationState`, `DesignSystem`, `Feature*`) directly.

## 3. State & Data Rules
- Holds only the single root `AppEnvironmentContainer` instance inside `AppBootstrapper` and invokes `environment.shutdown()` on process termination so Micro-VMs, MCP servers, WebViews, and PTY shells exit cleanly.

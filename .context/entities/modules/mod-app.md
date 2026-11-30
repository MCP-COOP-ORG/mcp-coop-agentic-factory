---
id: "mod:app"
entityType: "Module"
title: "App"
summary: "Thin executable entry target hosting @main AgenticFactoryApp, window scene sizing, graceful termination delegate, and <=60-line AppRootView."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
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
test_files:
  - "UITests/Support/UITestBase.swift"
relations:
  - type: "USES"
    target: "[[mod-app-composition]]"
---
# App

Thin executable entry target hosting `@main` `AgenticFactoryApp`, window scene sizing, bundle entitlements, graceful termination delegate, and `<= 60`-line `AppRootView`.

## 1. Architectural Role
- Declares the macOS application entry point (`AgenticFactoryApp`), `WindowGroup` with `1200x760` minimum geometry (`WindowMetrics`) and `WorkbenchSidebarCommands`, plus `AppLifecycleDelegate` (`NSApplicationDelegate`) backed by `TerminationReplyGate` for bounded async shutdown on quit.
- Delegates `100%` of domain logic, service wiring, localization, and UI composition to `mod-app-composition` inside `AgenticFactoryKit`.

## 2. Hard Invariants & Boundaries
- `AppRootView` stays strictly `<= 60` lines; `App/` imports ONLY `AppComposition`, `SwiftUI`, `AppKit`, and `Observation` — never internal package targets (`Engine*`, `PresentationState`, `DesignSystem`, `Feature*`).
- Zero synchronous POSIX, Keychain, or disk I/O calls on `Frame 0`; bootstrap runs asynchronously via `.task`.

## 3. State & Data Rules
- Holds only the single root `AppEnvironmentContainer` inside `@Observable` `AppBootstrapper` (supporting isolated test harness env overrides `MCP_COOP_PROFILE_ROOT` and `MCP_COOP_DISABLE_KEYCHAIN=1`) and invokes `environment.shutdown()` with a `4.0` s fallback timeout (`AppEnvironmentContainer.shutdownTimeoutSeconds`) so `MicroVM`s, MCP servers, `WKWebView`s, and PTY shells exit cleanly.

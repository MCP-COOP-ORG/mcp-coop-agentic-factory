---
id: "module:app.shell"
entityType: "Module"
title: "App Shell & Window Layout"
layer: "AppShell"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["window-group", "root-split-view", "menu-commands", "toolbar", "environment-injection"]
source_files:
  - "agentic-factory/agentic_factoryApp.swift"
  - "agentic-factory/ContentView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:feature.sidebar"
  - type: "DEPENDS_ON"
    target: "module:feature.detail-settings"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: App Shell & Window Layout (`module:app.shell`)

> Bootstraps the macOS application window, injects root theme and localization environments, wires global menu shortcuts, and coordinates the top-level split layout.

## 1. Architectural Responsibility
- Serves as the `AppShell` composition root, hosting the main `WindowGroup` with hidden titlebar styling and custom toolbar controls.
- Injects reactive `ThemePalette`, `Locale`, and `ColorScheme` values into the SwiftUI environment hierarchy while managing modal presentation of `SettingsModalView`.
- Enforces strict separation between window-level chrome and feature logic by delegating domain workflows to `SidebarView`, `WorkspaceSplitView`, and `MenuCommandBridge`.

## 2. Key Subsystems & Types
- **`agentic_factoryApp`** — Declares the application entry point, configures window toolbar style, and binds global `CommandGroup` keyboard shortcuts (`⌘F`).
- **`MenuCommandBridge`** — Bridges AppKit menu bar commands to the active responder chain via `@FocusedValue(\.sidebarCommandHandler)`.
- **`ContentView`** — Observes `ThemeManager` and `LanguageManager` singletons to apply live theme palettes, locale overrides, and settings sheet presentation.
- **`ContentView` & `agentic_factoryApp` (Squad Host)** — Hosts root environment injection and responder-chain lifecycle propagation for resident subagent squad sessions conforming to [[con-runtime-subagent-orchestration]].
- **`RootSplitView`** — Renders the custom zero-spacing horizontal layout placing `SidebarView`, `AppDivider`, and `DetailView` on either the leading or trailing window edge.

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-feature-sidebar]], [[mod-feature-detail-settings]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

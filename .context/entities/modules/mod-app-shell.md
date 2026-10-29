---
id: "module:app.shell"
entityType: "Module"
title: "App Shell & Window Root Split Layout"
layer: "AppShell"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swiftui", "window", "toolbar", "split-view"]
source_files:
  - "agentic-factory/agentic_factoryApp.swift"
  - "agentic-factory/ContentView.swift"
relations:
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

# Module: `AppShell` (`module:app.shell`)

## Responsibility
Manages the macOS `WindowGroup` entry point, hidden titlebar style, global keyboard shortcut bridge (`MenuCommandBridge`), custom horizontal split layout (`RootSplitView`), toolbar controls, and root environment injection for `ThemeManager` and `LanguageManager`.

## Key Types
* [`agentic_factoryApp`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/agentic_factoryApp.swift#L12-L26) — App entry point and `CommandGroup` shortcut wiring (`⌘F`).
* [`ContentView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/ContentView.swift#L12-L47) — Injects `.appTheme(activeTheme)`, `.environment(\.locale, activeLocale)`, `.preferredColorScheme`, and presents `SettingsModalView` sheet.
* [`RootSplitView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/ContentView.swift#L52-L129) — Custom `HStack(spacing: 0)` rendering `SidebarView`, `AppDivider(.vertical)`, and `DetailView` in `.leading` or `.trailing` placement.

---
id: "module:core.theme"
entityType: "Module"
title: "Core Theme & Design Tokens"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-01"
superseded_by: null
tags: ["macos", "swift", "swiftui", "theme", "design-tokens", "persistence"]
source_files:
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Theme/Manager/ThemeManager.swift"
  - "agentic-factory/Core/Theme/Models/AppDesignTokens.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Models/ThemeType.swift"
  - "agentic-factory/Core/Theme/Themes/LightTheme.swift"
  - "agentic-factory/Core/Theme/Themes/WarmGraphiteTheme.swift"
relations:
  - type: "EXPOSES"
    target: "contract:theme.palette"
  - type: "IMPLEMENTS"
    target: "contract:theme.palette"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Core.Theme` (`module:core.theme`)

## Responsibility
Owns the zero-hardcode design token system: semantic colors (`ThemePalette`, including surface, text, border, semantic status tokens `statusSuccess`, `statusInfo`, `statusWarning`, `statusError`, and `statusBadgeCutout`), zero-byte layout metric facade (`ThemeDimensions`, decomposed into 7 domain sub-structs `Common`, `Sidebar`, `Workspace`, `Prompt`, `Inspector`, `Settings`, `Preview` backed by `static let standard`), zero-byte typography facade (`ThemeTypography`), SF Symbols (`AppSymbols`), animations (`AppAnimations`), reactive theme switching (`ThemeManager`), and unified profile persistence (`AppProfileStore`).

## Key Types
* [`AppProfileStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/AppProfileStore.swift#L11-L70) — Strongly typed `UserDefaults`-backed profile store (`AppProfileStoring`) persisting `themeType` and `language` with `.system` defaults.
* [`ThemeManager`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Manager/ThemeManager.swift#L12-L54) — `@MainActor @Observable` manager resolving `LightTheme` or `WarmGraphiteTheme` from `ThemeType` and system `ColorScheme`, persisting changes via `AppProfileStoring`.
* [`ThemePalette`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/ThemePalette.swift#L11-L390) — Semantic palette protocol, zero-byte `ThemeDimensions` (`MemoryLayout<ThemeDimensions>.size == 0`) with 7 static domain sub-structs (`Common`, `Sidebar`, `Workspace`, `Prompt`, `Inspector`, `Settings`, `Preview`), and zero-byte `ThemeTypography` (`MemoryLayout<ThemeTypography>.size == 0`).
* [`AppSymbols` & `AppAnimations`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/AppDesignTokens.swift#L11-L160) — Centralized SF Symbol names (including `workspaceColumnHooks`, `workspaceColumnMCP`, `workspaceColumnModels`, `workspaceColumnRulesAndSkills`, and Xcode Source Control symbols `a.square.fill`, `m.square`, `d.square.fill`), animation curves, and opacity tokens.
* [`WarmGraphiteTheme`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Themes/WarmGraphiteTheme.swift#L10-L38) & [`LightTheme`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Themes/LightTheme.swift#L10-L38) — Concrete dark and light palettes inheriting `dimensions` and `typography` via protocol extension defaults.

---
id: "module:core.theme"
entityType: "Module"
title: "Core Theme & Visual Design Tokens"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "theme", "design-system"]
source_files:
  - "agentic-factory/Core/Theme/Manager/ThemeManager.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Models/ThemeType.swift"
  - "agentic-factory/Core/Theme/Models/AppDesignTokens.swift"
  - "agentic-factory/Core/Theme/Themes/WarmGraphiteTheme.swift"
  - "agentic-factory/Core/Theme/Themes/LightTheme.swift"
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
Provides reactive theme resolution (`ThemeManager`), semantic color palettes (`WarmGraphiteTheme`, `LightTheme`), layout metrics (`ThemeDimensions`), typography (`ThemeTypography`), SF Symbols (`AppSymbols`), and animations (`AppAnimations`).

## Key Types
* [`ThemeManager`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Manager/ThemeManager.swift#L12-L36) — `@MainActor @Observable` manager resolving `ThemePalette` for `.system`, `.warmGraphite`, and `.light`.
* [`ThemeType`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/ThemeType.swift#L10-L27) — Enum of available theme modes.
* [`WarmGraphiteTheme`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Themes/WarmGraphiteTheme.swift#L10-L31) & [`LightTheme`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Themes/LightTheme.swift#L10-L31) — Concrete `ThemePalette` implementations.
* [`AppSymbols`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/AppDesignTokens.swift#L11-L30) & [`AppAnimations`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/AppDesignTokens.swift#L33-L42) — Visual design tokens.

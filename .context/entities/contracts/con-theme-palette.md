---
id: "contract:theme.palette"
entityType: "Contract"
title: "ThemePalette, ThemeDimensions & ThemeTypography Contract"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "theme", "design-tokens"]
source_files:
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Manager/ThemeManager.swift"
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: `ThemePalette` (`contract:theme.palette`)

## Purpose
Defines the semantic visual contract for all surfaces, text hierarchies, borders, dividers, layout dimensions (`ThemeDimensions`), and font scales (`ThemeTypography`) across the application.

## Key Symbols & Environment Injection
* **`protocol ThemePalette: Sendable`** ([`ThemePalette.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/ThemePalette.swift#L11-L34))
  * Identity & scheme: `id: String`, `@MainActor var displayName: String`, `colorScheme: ColorScheme`
  * Surfaces: `surfaceWindow`, `surfaceSidebar`, `surfaceContent`, `surfaceHover`
  * Text: `textPrimary`, `textSecondary`, `textMuted`
  * Borders: `borderSubtle`, `divider`
  * Metrics: `dimensions: ThemeDimensions`, `typography: ThemeTypography`
* **SwiftUI Environment:** Injected via `.appTheme(_:)` modifier and read via `@Environment(\.theme)` ([`ThemeManager.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Manager/ThemeManager.swift#L42-L56)).

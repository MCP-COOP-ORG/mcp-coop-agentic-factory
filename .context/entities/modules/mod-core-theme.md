---
id: "module:core.theme"
entityType: "Module"
title: "Theme Engine & Design Tokens"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["theme-manager", "theme-palette", "theme-dimensions", "typography", "sf-symbols"]
source_files:
  - "agentic-factory/Core/Theme/Manager/ThemeManager.swift"
  - "agentic-factory/Core/Theme/Models/AppDesignTokens.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Models/ThemeType.swift"
  - "agentic-factory/Core/Theme/Themes/LightTheme.swift"
  - "agentic-factory/Core/Theme/Themes/WarmGraphiteTheme.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "EXPOSES"
    target: "contract:theme.palette"
  - type: "IMPLEMENTS"
    target: "contract:theme.palette"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Theme Engine & Design Tokens (`module:core.theme`)

> Owns the zero-hardcode design token system for semantic colors, layout dimensions, typography, SF Symbols, animations, and KVO-backed macOS appearance resolution.

## 1. Architectural Responsibility
- Provides the `Core` design system contract (`ThemePalette`) and reactive theme manager (`ThemeManager`) injected at the root of the SwiftUI hierarchy.
- Resolves `.system` appearance via KVO on `NSApp.effectiveAppearance` rather than `@Environment(\.colorScheme)` to avoid `.preferredColorScheme` override loops on macOS.
- Enforces zero runtime memory overhead for layout and font tokens through zero-byte `ThemeDimensions` and `ThemeTypography` facades (`MemoryLayout.size == 0`).

## 2. Key Subsystems & Types
- **`ThemeManager` & `ThemeType`** — `@MainActor @Observable` manager resolving `WarmGraphiteTheme` or `LightTheme` from `.system`, `.light`, or `.dark` preferences persisted in `AppProfileStoring`.
- **`ThemePalette`** — Protocol defining semantic surface, text, border, accent, and status color tokens (`statusSuccess`, `statusInfo`, `statusWarning`, `statusError`).
- **`ThemeDimensions` & `ThemeTypography`** — Zero-byte token facades organizing all `CGFloat` layout metrics into 7 domain sub-structs (`Common`, `Sidebar`, `Workspace`, `Prompt`, `Inspector`, `Settings`, `Preview`) and semantic fonts.
- **`AppSymbols` & `AppAnimations`** — Centralized SF Symbol name tokens, spring animation curves, and opacity constants used across all views.
- **`WarmGraphiteTheme` & `LightTheme`** — Concrete dark (`#191919` / `#262524`) and light (`#FAF9F6` / `#F2F0EC`) palettes conforming to `ThemePalette`.
- **`AppDesignTokens` (Subagent Metrics & Accents)** — Provides layout metrics (`indentationLevel * 12pt`), lifecycle colors, and accessory styling conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-theme-palette]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-core-localization]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

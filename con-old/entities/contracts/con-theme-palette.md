---
id: "contract:theme.palette"
entityType: "Contract"
title: "Theme Palette & Design Tokens"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-07"
superseded_by: null
tags: ["theme-palette", "design-tokens", "warm-graphite", "light-theme"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: Theme Palette & Design Tokens (`contract:theme.palette`)

> Defines the semantic visual contract for surface colors, text hierarchies, status accents, layout dimensions, typography scales, SF Symbols, and KVO-backed macOS appearance resolution.

## 1. Scope & Architectural Invariants
- Centralizes 100% of color tokens (`ThemePalette`), layout metrics (`ThemeDimensions`), font hierarchies (`ThemeTypography`), symbols (`AppSymbols`), and animations (`AppAnimations`) inside `Core/Theme`.
- Prohibits magic numbers, raw `Color(red:green:blue:)` literals, hardcoded font sizes, and inline SF Symbol strings across all `Features` and `AppShell` views.
- Resolves `.system`, `.light` (`LightTheme`), and `.warmGraphite` (`WarmGraphiteTheme`) appearance modes via `ThemeManager.shared.activePalette` using KVO on `NSApp.effectiveAppearance` rather than `@Environment(\.colorScheme)`.

## 2. Acceptance Criteria
- **`C-1` (Semantic `ThemePalette` Protocol):** Exposes `surfaceWindow`, `surfaceSidebar`, `surfaceContent`, `surfaceHover`, `textPrimary`, `textSecondary`, `textMuted`, `statusSuccess`, `statusInfo`, `statusWarning`, `statusError`, `borderSubtle`, and `divider`.
- **`C-2` (Domain-Scoped `ThemeDimensions` & `ThemeTypography`):** Groups all `CGFloat` layout metrics (`Sidebar`, `Workspace`, `Inspector`, `Settings`, `Prompt`, `Tile`, `DiffViewer`) in `ThemeDimensions` and font tokens in `ThemeTypography`.
- **`C-3` (Centralized `AppSymbols` & `AppAnimations`):** Declares all semantic SF Symbol names in `AppSymbols` and standard spring/ease transitions in `AppAnimations`.
- **`C-4` (SwiftUI Environment Injection & macOS System Sync):** Injects the active palette via `.appTheme(_:)` (`@Environment(\.theme)`) and observes `NSApp.effectiveAppearance` via KVO so `.system` mode tracks macOS Light/Dark switches in real time.

## 3. Key Protocols & Domain Types
- **`ThemePalette`** — Sendable protocol implemented by `WarmGraphiteTheme` and `LightTheme` supplying semantic colors, `ThemeDimensions`, and `ThemeTypography`.
- **`ThemeManager`** — Main-actor observable manager persisting `ThemeType` in `AppProfileStore` and resolving `.system` appearance via `NSApp.effectiveAppearance`.
- **`ThemeDimensions` & `ThemeTypography`** — Value-type token structs holding every layout dimension, corner radius, spacing constant, and font scale in the app.
- **`AppSymbols` & `AppAnimations`** — Static registries for SF Symbol identifiers and reusable SwiftUI animation curves.

## 4. Participating Graph Nodes
- **Modules:** [[mod-core-theme]], [[mod-core-components]], [[mod-app-shell]], [[mod-feature-sidebar]], [[mod-feature-workspace]], [[mod-feature-inspector]], [[mod-feature-detail-settings]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]]

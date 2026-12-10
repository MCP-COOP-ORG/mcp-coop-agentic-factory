---
id: "mod:design-system.tokens"
entityType: "Module"
title: "DesignSystem — Tokens"
summary: "Single source of truth for ThemePalette presets (Light, Parchment, WarmGraphite, Blueprint), scale/typography/animation tokens, AppSymbols registry, and appearance KVO."
layer: "Presentation"
status: "active"
updated_at: "2026-11-30"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["theme-palette", "symbol-registry", "scale-tokens"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols+Features.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/DSTelemetryPalette.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/DesignSystemScaleTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/SystemAppearanceObserver.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/ThemePalette.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/BlueprintTheme.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/LightTheme.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/ParchmentTheme.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/WarmGraphiteTheme.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/DSPopoverSurfaceTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/DesignSystemVisualKitTests.swift"
relations: []
---
# DesignSystem — Tokens

Single source of truth for ThemePalette presets (Light, Parchment, WarmGraphite, Blueprint), scale/typography/animation tokens, AppSymbols registry, and appearance KVO.

## 1. Architectural Role
- Defines semantic color slots, DSTone mappings, numeric spacing/radius/stroke/opacity scales, DSTypography, DSAnimation, and the validated AppSymbols catalog.
- Observes NSApp.effectiveAppearance via SystemAppearanceObserver KVO to resolve Light/Dark/System palettes without view-update feedback loops.

## 2. Hard Invariants & Boundaries
- Prohibits any ThemePalette existentials, raw hex colors or SF Symbol string literals outside this module, and direct UserDefaults writes.

## 3. State & Data Rules
- SystemAppearanceObserver publishes effective system dark/light changes; all token registries are immutable constants.

---
id: "mod:design-system.primitives"
entityType: "Module"
title: "DesignSystem — Primitives"
summary: "Foundational atomic controls built on unified DSButtonStyle (Bare/Pill x S/M/L x DSTone), DSButtonLabel, DSMarkdownBlocksView, elevated chat bubble primitives, and Liquid Glass surfaces."
layer: "Presentation"
status: "active"
updated_at: "2026-11-30"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["atomic-controls", "plain-styling", "surface-atoms"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSActivityRing.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSButtonStyle.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSButtonStyleTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSChatConveyorPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSChatPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSConcentricRingsView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSGitBranchIcon.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSGlassSurfacePrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSIconFilterBar.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSInputAndSelectionPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSMarkdownBlockParser.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSMarkdownBlocksView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSSurfaceAndBadgePrimitives.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/DSButtonStyleResolverTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/DSMarkdownBlockParserTests.swift"
relations: []
---
# DesignSystem — Primitives

Foundational atomic controls built on unified DSButtonStyle (Bare/Pill x S/M/L x DSTone), DSButtonLabel, and DSButtonTokenResolver, plus DSMenuOptionButton, DSIconFilterBar, DSTextField, DSToggle, DSSegmentedControl, DSSurfaceCard, DSBadge, DSChip, and DSDivider.

## 1. Architectural Role
- Implements the single-source-of-truth native ButtonStyle strategy (`DSButtonStyle` + `DSButtonTokenResolver`), the single Material SSOT (`DSGlassSurfacePrimitives`: `.dsLiquidGlassSurface` with `accessibilityReduceTransparency` opaque `surfaceElevated` fallback, optional `hasMatteBacking` and `showsRimStroke`, plus `DSRecessedSurfaceBackground` / `.dsRecessedSurface`), and core surface/input atoms over ThemePalette, DSTypography, PointerHoverBridge, and DesignSystem scale tokens.
- Unifies all binary toggles (`DSToggle`, tile toggles in `DSTileContent` via `DSSwitchToggleStyle`) and multi-option segmented switchers (`DSSegmentedControl`) onto a single switch engine sharing concentric track geometry, sliding Liquid Glass thumb (`matchedGeometryEffect` + `DSAnimation.panelSpring`), green `statusSuccess` active tint on toggles, keyboard arrow navigation (`←`/`→`), per-item tooltips, and VoiceOver traits.
- Eliminates system Aqua bezels via `.buttonStyle(.ds(...))` for all interactive buttons and `.buttonStyle(.plain)` strictly for structural containers/toggles/segments, with `.focusEffectDisabled()`, native press feedback, tooltips, and unified pointer hover.
- Supplies reusable editorial Markdown rendering (`DSMarkdownBlockParser` + `DSMarkdownBlocksView` + `DSMarkdownBlockCache`: headings, paragraphs, hanging-indent lists, accented blockquotes, dividers, and copyable code cards) and elevated chat surface primitives (`.dsChatBubbleElevation(in:fill:)`, `DSChatMetrics`, `DSCopyIconButton`, `DSAgentTaskRatingBar`, `DSAgentAvatar`, `DSMessageStatusGlyph`) with zero `Domain` imports.

## 2. Hard Invariants & Boundaries
- Forbids .bordered/.borderedProminent styles, bespoke hand-rolled segmented switchers outside `DSSegmentedControl`, raw `.toggleStyle(.switch)` controls outside `DSSwitchToggleStyle`, magic layout numbers, domain entity imports, and store dependencies.

## 3. State & Data Rules
- Tracks only local hover/press visual feedback and caller-supplied value bindings.

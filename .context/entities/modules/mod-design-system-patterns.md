---
id: "mod:design-system.patterns"
entityType: "Module"
title: "DesignSystem — Patterns"
summary: "Reusable multi-part UI molecules including DSTile/DSTileContent/DSTileDeck, DSCardDragPinRail, DSInfoTile, DSTreeRow, DSBanner, DSPopoverContainer, DSModalFrame, and TabbedCardContainer."
layer: "Presentation"
status: "active"
updated_at: "2026-11-30"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["ui-molecules", "composite-patterns", "modal-and-tree"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSCardDragPinRail.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSHandoffEnvelopeBodyView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSInfoTile.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSModalFrame.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSPopoverAndModal.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSTile.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSTileContent.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSTileDeck.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/DSTreeRowAndBanner.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/TabbedCardContainer+AccessoryBars.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/TabbedCardContainer.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/TabbedCardShapes.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Patterns/TabbedCardSurfaceStyle.swift"
test_files: []
relations: []
---
# DesignSystem — Patterns

Reusable multi-part UI molecules including DSInfoTile, DSTreeRow, DSBanner, DSPopoverContainer, DSModalFrame, and TabbedCardContainer.

## 1. Architectural Role
- Composes atomic primitives into the unified responsive tile system (DSTile in S/M/L/XL sizes, DSTileContent 3-row adaptive layout, DSTileDeck horizontal ribbon with `DSPopoverHeader` popover, Pin/Rail-D&D, and fixed-height empty state, plus DSCardDragPinRail), standardized tree rows, inline alert banners, the two-entity macOS 26 Liquid Glass popover system (`DSPopoverContainer` with configurable `spacing` supporting `.nativeGlass`, `.floatingGlass(showsBottomTail:)`, and `.floatingCapsule`, `DSPopoverHeader` with optional `subtitle`, fluent `.showsDivider(_:)`, and trailing slot, `DSAdaptivePopoverScrollView` for geometry-driven auto-height scrolling, and four standardized templates: Selector, Inspector/Passport, Confirm, Hover/Preview), unified configurable modal frames (DSModalFrame with two-phase ModalCardLayout/AdaptiveModalContentLayout, ViewThatFits vertical auto-scroll, configurable closeButtonTone, and DSModalSize/DSModalPlacement presets), and Liquid Glass trapezoidal folder-tab cards (TabbedCardContainer with edge-anchored .onGeometryChange tab widths for lag-free sidebar animations).
- Both DSModalFrame and TabbedCardContainer share `.dsLiquidGlassSurface` outer frames and `DSRecessedSurfaceBackground` (inner shadow + GPU `fineGrainNoise` shader, plus optional sepia tint and radial fade mask on cards).

## 2. Hard Invariants & Boundaries
- Accepts pure presentation props and ViewBuilder slots only; forbids direct coupling to PresentationState stores, ModalRouter, or WorkbenchShell.

## 3. State & Data Rules
- Stateless or Binding-driven presentation containers.

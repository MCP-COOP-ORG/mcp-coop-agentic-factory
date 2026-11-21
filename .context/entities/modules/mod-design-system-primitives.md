---
id: "mod:design-system.primitives"
entityType: "Module"
title: "DesignSystem — Primitives"
summary: "Foundational .plain-styled atomic controls (DSActivityRing, DSButton, DSIconButton, DSIconMenuButton, DSMenuOptionButton, DSIconFilterBar, DSTextField, DSToggle, DSSegmentedControl, DSSurfaceCard, DSBadge, DSChip, DSDivider)."
layer: "Presentation"
status: "active"
updated_at: "2026-11-21"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["atomic-controls", "plain-styling", "surface-atoms"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSActivityRing.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSButtonPrimitives+IconSlotAndModifiers.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSButtonPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSChatPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSConcentricRingsView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSGitBranchIcon.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSIconFilterBar.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSInputAndSelectionPrimitives.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSSurfaceAndBadgePrimitives.swift"
test_files: []
relations: []
---
# DesignSystem — Primitives

Foundational .plain-styled atomic controls (DSButton, DSIconButton, DSIconMenuButton, DSMenuOptionButton, DSIconFilterBar, DSTextField, DSToggle, DSSegmentedControl, DSSurfaceCard, DSBadge, DSChip, DSDivider).

## 1. Architectural Role
- Implements the core interactive and surface building blocks of the UI kit over ThemePalette, DSTypography, and DesignSystem scale tokens.
- Resets legacy system Aqua bezels via .buttonStyle(.plain), .textFieldStyle(.plain), .focusEffectDisabled(), rectangular hit targets, and unified pointer hover.

## 2. Hard Invariants & Boundaries
- Forbids .bordered/.borderedProminent styles, magic layout numbers, domain entity imports, and store dependencies.

## 3. State & Data Rules
- Tracks only local hover/press visual feedback and caller-supplied value bindings.

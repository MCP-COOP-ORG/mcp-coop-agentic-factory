---
id: "mod:design-system.gallery"
entityType: "Module"
title: "DesignSystem — Gallery"
summary: "Interactive storybook view rendering every ThemePalette token, atomic primitive, molecular pattern, and shell component in Light and Dark themes."
layer: "Presentation"
status: "active"
updated_at: "2026-11-29"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["component-storybook", "visual-regression", "theme-preview"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Gallery/DesignSystemGalleryPopoversSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Gallery/DesignSystemGalleryView.swift"
test_files: []
relations: []
---
# DesignSystem — Gallery

Interactive storybook view rendering every ThemePalette token, atomic primitive, molecular pattern, and shell component in Light and Dark themes.

## 1. Architectural Role
- Hosts `DesignSystemGalleryView` and `DesignSystemGalleryPopoversSectionView` (showcasing all four popover templates and `.nativeGlass`/`.floatingGlass`/`.floatingCapsule` surface modes) with live search and theme switching for sub-second preview iteration without compiling engine targets.

## 2. Hard Invariants & Boundaries
- Depends exclusively on DesignSystem and Domain; demo callbacks remain optional so previews run standalone.

## 3. State & Data Rules
- Maintains local transient preview-filter and demo toggle state only.

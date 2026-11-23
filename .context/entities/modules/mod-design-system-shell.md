---
id: "mod:design-system.shell"
entityType: "Module"
title: "DesignSystem — Shell"
summary: "Slot-based four-zone WorkbenchShell window container, header toolbar, typed slot tab enums, resizable split state, and tiled SVG window background."
layer: "Presentation"
status: "active"
updated_at: "2026-11-23"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["window-layout", "four-slot-shell", "header-toolbar"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/AppBackgroundPatternView.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchBreadcrumbButton.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchLayoutState.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchShell.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchSidebarTabs.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchToolbarButtons.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/ThemeAndWorkbenchLayoutTests.swift"
relations: []
---
# DesignSystem — Shell

Slot-based four-zone WorkbenchShell window container, header toolbar, typed slot tab enums, resizable split state, and tiled SVG window background.

## 1. Architectural Role
- Provides WorkbenchShell (leading sidebar, center main, center bottom, trailing sidebar with 12pt slotPadding), WorkbenchHeaderBar (matte Liquid Glass surface via .dsLiquidGlassSurface with hasMatteBacking, injected centerContent slot, native double-click zoom/minimize respecting AppleActionOnDoubleClick, and DSButtonStyle-backed toolbar/breadcrumb buttons), and AppBackgroundPatternView loaded from Bundle.module.
- Manages collapsible sidebars, center/bottom slot swap, divider geometry, and typed tab metadata without knowing which feature widgets occupy each slot.

## 2. Hard Invariants & Boundaries
- Zero imports of Feature* widgets, PresentationState business stores, Engine* targets, or Bundle.main; uses AppAccessibilityIDs.Shell exclusively.

## 3. State & Data Rules
- WorkbenchLayoutState owns purely geometric split ratios, collapsed flags, and active slot tab selections on the main actor.

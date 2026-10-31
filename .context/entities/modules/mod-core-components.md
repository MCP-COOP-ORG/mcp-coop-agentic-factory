---
id: mod-core-components
type: module
status: active
created: 2026-10-29
updated: 2026-10-31
author: agent
tags: [swiftui, components, design-system, dry]
depends_on: [mod-core-theme, mod-core-localization, mod-core-accessibility]
---

# Shared UI Components (`Core/Components`)

## Summary
A collection of reusable, stateless (or minimally stateful) SwiftUI components that enforce visual consistency across `Sidebar`, `Workspace`, `Inspector`, and `Settings`.

## Key Components
- **`AppColumnHeaderView`**: Unified top column header displaying an optional SF Symbol and localized title.
- **`AppDivider`**: 1pt horizontal or vertical divider styled with `theme.divider`.
- **`AppIconButton`**: Minimalist icon-only button with hover background pill (`iconButtonHoverPadding`) and localized tooltip (`.help(...)`).
- **`AppScrollEdgeFadeModifier`**: Reusable view modifier (`.appScrollEdgeFade(...)`) that renders subtle top/bottom linear gradient masks when scrollable content overflows vertically.
- **`AppSegmentedTabPicker` & `SegmentedTabState` & `AppSortState`**:
  - `AppSegmentedTabItem`: Protocol for enum-driven tab items (`title`, `systemImage`, `tooltip`, `accessibilityID`).
  - `AppSegmentedPickerConfig`: Value-type configuration (`labelStyle: .iconAndTitle | .iconOnly | .titleOnly`, `distribution: .compact | .equalWidth`, `showsTooltips: Bool`) with presets `.standard`, `.sortBarIconOnly`, and `.sortBarIconAndTitle`.
  - `AppSortCriterion`, `AppSortOption<Criterion>`, & `AppSortState<Criterion>`: Generic capsule sort/filter state machine built on `SegmentedTabState` that guarantees the leading item is always `.reset` (`All / Reset Sort` with `AppSymbols.sortResetAll`), followed by domain criteria.
  - `SegmentedTabState<Tab>`: Generic state machine handling available tabs, active selection, fallback on reconfiguration, and selection callbacks.
  - `AppSegmentedTabPicker<Item>`: Capsule-shaped segmented control with smooth `matchedGeometryEffect` thumb transitions, equal-width or compact distribution, and optional tooltips.
  - `AppTabPlaceholderView<Item>`: Centered icon + title placeholder view for active tabs and sort states.
- **`AppSurfaceCardView`**: Rounded container card (`settingsCardCornerRadius`) with a 1pt subtle border (`borderSubtle`).
- **`SidebarActionRowButton`**: Unified interactive row used across the main sidebar and settings navigation.

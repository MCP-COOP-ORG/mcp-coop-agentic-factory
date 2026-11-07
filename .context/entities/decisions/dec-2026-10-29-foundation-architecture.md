---
id: "decision:2026-10-29.foundation-architecture"
entityType: "DecisionLog"
title: "Foundation Architecture Decisions"
layer: "CrossCutting"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-07"
superseded_by: null
tags: ["design-tokens", "zero-magic", "split-layout", "mini-rail", "profile-persistence"]
source_files: []
relations:
  - type: "EXPOSES"
    target: "contract:theme.palette"
  - type: "EXPOSES"
    target: "contract:localization.catalog"
---

# Decision Log: Foundation Architecture Decisions (`decision:2026-10-29.foundation-architecture`)

> Foundational architectural decisions establishing Clean Architecture layer boundaries, zero-magic token registries, adaptive split layout, live localization, and profile persistence.

## 1. Active Decisions (`status: active`)

### `DEC-2026-10-29-01`: Zero Magic Numbers & Strings Policy
- **Context:** Hardcoded dimensions, font sizes, SF Symbol names, and raw strings cause visual drift and brittle UI maintenance.
- **Decision:** Centralize every metric (`ThemeDimensions`), font (`ThemeTypography`), color (`ThemePalette`), symbol (`AppSymbols`), animation (`AppAnimations`), string (`AppStrings`), and accessibility ID (`AppAccessibilityIDs`) in `Core/` registries ([[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]]).

### `DEC-2026-10-29-02`: Custom Adaptive Split Layout & Mini-Rail (`52pt`)
- **Context:** Native `NavigationSplitView` hides the sidebar completely on collapse and cannot dynamically move the sidebar between leading and trailing window edges.
- **Decision:** Implement a custom `HStack` split layout in [[mod-app-shell]] controlled by [[mod-feature-sidebar]] that collapses to a `52pt` icon-only Mini-Rail and supports live `.leading` / `.trailing` edge placement.

### `DEC-2026-10-29-03`: Borderless Minimalist Sidebar & Tile Chrome
- **Context:** Default macOS bordered controls introduce visual clutter and inconsistent alignment across dense IDE panels.
- **Decision:** Standardize on borderless primitives (`AppIconButton`, `SidebarActionRowButton`, `AppInfoTileView`) in [[mod-core-components]] with shared horizontal alignment axes and semantic hover states.

### `DEC-2026-10-29-04`: Dual-Mode Live Localization (`System Auto` + Override)
- **Context:** The application must follow macOS system locale (`en` / `ru`) by default while supporting instant in-app language switching without process restart.
- **Decision:** Resolve `activeLocale` and `.lproj` bundles reactively through `@Observable LanguageManager` in [[mod-core-localization]] governed by [[con-localization-catalog]].

### `DEC-2026-10-29-05`: Mirrored Test Hierarchy & Deterministic UI Verification
- **Context:** Unit and UI test suites must remain discoverable and locale-independent on any developer or CI machine.
- **Decision:** Mirror `Core/` and `Features/` directories inside [[mod-tests-suite]] using `Swift Testing` (`@Test`, `#expect`) and `XCUITest` anchored on `AppAccessibilityIDs`.

### `DEC-2026-10-29-06`: Unified App Profile Persistence
- **Context:** User preferences (`ThemeType`, `AppLanguage`, `ExternalIDEType`, trusted hook digests) must persist across launches with isolated test stores.
- **Decision:** Persist all profile settings via `AppProfileStore` (`AppProfileStoring`) in [[mod-core-sandbox]] and bind them to [[mod-feature-detail-settings]].

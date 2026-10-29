---
id: "decision:2026-10-29.foundation-architecture"
entityType: "Decision"
title: "Foundation Architectural Decisions (2026-10-29)"
layer: "Architecture"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "architecture", "solid", "dry", "zero-magic"]
source_files:
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Localization/Manager/LanguageManager.swift"
  - "agentic-factory/Features/Sidebar/ViewModels/SidebarViewModel.swift"
  - "agentic-factory/Features/Settings/Views/SettingsModalView.swift"
relations:
  - type: "GOVERNED_BY"
    target: "contract:theme.palette"
  - type: "GOVERNED_BY"
    target: "contract:localization.catalog"
---

# Decision Log: Foundation Architecture (`decision:2026-10-29.foundation-architecture`)

## Active Decisions (`status: active`)

### `DEC-2026-10-29-01`: Zero Magic Numbers & Strings Policy
* **Context:** UI drift and brittle maintenance occur when padding, widths, font sizes, SF Symbol names, or strings are hardcoded across views.
* **Decision:** Every dimension (`CGFloat`), font (`Font`), symbol (`AppSymbols`), animation (`AppAnimations`), string (`AppStrings`), and accessibility ID (`AppAccessibilityIDs` / `UITestTokens`) must reside in `Core/` token registries. Views only reference semantic tokens.

### `DEC-2026-10-29-02`: Custom Adaptive Split Layout & Mini-Rail (52pt)
* **Context:** Native `NavigationSplitView` hides the sidebar completely on collapse and does not support dynamically moving the sidebar between the leading (left) and trailing (right) window edges.
* **Decision:** Implemented a custom `HStack` split layout in `ContentView` controlled by `SidebarViewModel`. Collapsing shrinks the sidebar to a `52pt` compact Mini-Rail (`sidebarCompactWidth`), and a adjacent toolbar button toggles placement between `.leading` and `.trailing`.

### `DEC-2026-10-29-03`: Borderless Minimalist Sidebar Chrome
* **Context:** Standard macOS bordered button styles introduce visual clutter and inconsistent left/right alignment in the sidebar.
* **Decision:** Created `AppIconButton` (`.minimal` / `.bordered`) and `SidebarActionRowButton` (`buttonStyle(.plain)`) sharing unified horizontal padding (`sidebarHorizontalPadding = 12`, `sidebarRowInnerHorizontalPadding = 8`) so all icons and labels align on a single vertical axis.

### `DEC-2026-10-29-04`: Dual-Mode Localization (`System Auto` + Live Override)
* **Context:** The app must follow macOS system language (`en` / `ru`) out of the box, fit App Store Connect metadata requirements (`Info.plist`, `Localizable.xcstrings`), and allow live in-app switching without restart.
* **Decision:** Built `@Observable LanguageManager` resolving `activeLocale` and `activeBundle` dynamically from `.lproj` bundles, backing all `AppStrings` properties.

### `DEC-2026-10-29-05`: Mirrored Test Hierarchy & Deterministic UI Tests
* **Context:** Unit and UI tests must remain discoverable and deterministic regardless of developer machine locale.
* **Decision:** Mirrored `Core/` and `Features/` directories in `agentic-factoryTests` (`Swift Testing` + `@MainActor`) and `agentic-factoryUITests` (`XCUITest` using `AppAccessibilityIDs` / `UITestTokens`).

### `DEC-2026-10-29-06`: Unified App Profile Persistence & Reusable Settings Containers
* **Context:** User preferences configured in `SettingsModalView` (such as visual theme and interface language) must persist across app restarts with `.system` defaults, while avoiding duplicate button/row components.
* **Decision:** Created `AppProfileStore` (`AppProfileStoring`) backed by `UserDefaults` with generic `RawRepresentable` helpers and integrated it with `ThemeManager` and `LanguageManager`. Extended `SidebarActionRowButton` with `isSelected` and optional `systemImage` for reuse in the Settings sidebar, and built `ThemeModePickerView` directly out of `AppIconButton` atoms inside reusable `SettingsSectionCardView` / `SettingsRowView` containers.

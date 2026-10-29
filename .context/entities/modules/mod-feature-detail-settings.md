---
id: "module:feature.detail-settings"
entityType: "Module"
title: "Detail Workspace & Settings Modal"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "detail", "settings", "general", "appearance"]
source_files:
  - "agentic-factory/Features/Detail/Views/DetailView.swift"
  - "agentic-factory/Features/Settings/Views/SettingsModalView.swift"
  - "agentic-factory/Features/Settings/Views/GeneralSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift"
  - "agentic-factory/Features/Settings/Models/SettingsSection.swift"
  - "agentic-factory/Features/Settings/ViewModels/SettingsViewModel.swift"
  - "agentic-factory/Features/Settings/Components/SettingsSectionCardView.swift"
  - "agentic-factory/Features/Settings/Components/ThemeModePickerView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.Detail & Settings` (`module:feature.detail-settings`)

## Responsibility
Provides the primary right-hand workspace area (`DetailView`) and the 80%-scaled modal settings sheet (`SettingsModalView`) featuring a 20% left navigation sidebar (`SettingsSection`: `.general`, `.appearance`) and an 80% right content column with `GeneralSettingsView` and `AppearanceSettingsView`.

## Key Views, Models & Components
* [`DetailView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Detail/Views/DetailView.swift#L12-L26) — Main content area reading `@Environment(\.theme)` and localized empty states from `AppStrings`.
* [`SettingsModalView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/SettingsModalView.swift#L11-L131) — Modal sheet scaled to `settingsParentScale` (`0.80`) with left navigation reusing `SidebarActionRowButton` and right detail column.
* [`GeneralSettingsView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/GeneralSettingsView.swift#L11-L15) — First settings tab (`General`) rendering the page header (`SettingsPageHeaderView(section: .general)`).
* [`AppearanceSettingsView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift#L12-L44) — `Appearance` settings tab with section header, 3-icon theme switcher, and native SwiftUI `.menu` language picker inside `SettingsSectionCardView`.
* [`SettingsSection`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Models/SettingsSection.swift#L11-L58) & [`SettingsViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/ViewModels/SettingsViewModel.swift#L11-L27) — Strongly typed navigation model and `@Observable` state machine for settings tabs.
* [`SettingsPageHeaderView`, `SettingsSectionCardView` & `SettingsRowView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Components/SettingsSectionCardView.swift#L11-L82) & [`ThemeModePickerView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Components/ThemeModePickerView.swift#L12-L44) — Reusable settings header, card/row containers, and segmented icon picker built on `AppIconButton`.

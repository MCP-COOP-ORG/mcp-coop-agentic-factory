---
id: "module:feature.detail-settings"
entityType: "Module"
title: "Settings Modal — General, Appearance, Dynamic Projects & Conversations"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-03"
superseded_by: null
tags: ["macos", "swift", "swiftui", "settings", "general", "appearance", "models", "projects", "conversations"]
source_files:
  - "agentic-factory/Features/Settings/Views/SettingsModalView.swift"
  - "agentic-factory/Features/Settings/Views/GeneralSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/ModelsSettingsView.swift"
  - "agentic-factory/Features/Settings/Models/SettingsSection.swift"
  - "agentic-factory/Features/Settings/ViewModels/SettingsViewModel.swift"
  - "agentic-factory/Features/Settings/Components/SettingsSectionCardView.swift"
  - "agentic-factory/Features/Settings/Components/ThemeModePickerView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:sidebar.projects-conversations"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.Settings` (`module:feature.detail-settings`)

## Responsibility
Provides the 80%-scaled modal settings sheet (`SettingsModalView`) with extensible sidebar subgroups (`Settings`, dynamic `Projects`, `Not in Project`).

## Key Views, Models & Components
* [`SettingsModalView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/SettingsModalView.swift#L14-L182) — Modal sheet scaled to `settingsParentScale` (`0.80`) with grouped left navigation (`viewModel.sidebarGroups`) reusing `SidebarActionRowButton`, supporting `initialSection` and dynamic `projects: [ProjectResourceConfig]` (`AC-8`).
* [`SettingsSidebarGroupKind`, `SettingsSidebarGroup` & `SettingsSection`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Models/SettingsSection.swift#L14-L161) & [`SettingsViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/ViewModels/SettingsViewModel.swift#L16-L50) — Open-Closed subgroup architecture (`.settings` -> `[.general, .appearance]`, `.projects` -> `projects.map(SettingsSection.project)`, `.notInProject` -> `[.conversations]`).
* [`GeneralSettingsView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/GeneralSettingsView.swift#L11-L16) & [`AppearanceSettingsView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift#L12-L41) — Tab content views rendered below the centralized `SettingsPageHeaderView`.
* [`SettingsPageHeaderView`, `SettingsSectionCardView` & `SettingsRowView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Components/SettingsSectionCardView.swift#L11-L73) & [`ThemeModePickerView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Components/ThemeModePickerView.swift#L12-L44) — Reusable settings header, card/row containers (reusing `AppSurfaceCardView`), and segmented icon picker built on `AppIconButton`.

---
id: "module:feature.detail-settings"
entityType: "Module"
title: "Settings Modal Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["settings-modal", "model-catalog-ui", "theme-picker", "project-settings", "external-ide", "context-graph-mode"]
source_files:
  - "agentic-factory/Features/Settings/Views/SettingsModalView.swift"
  - "agentic-factory/Features/Settings/Views/GeneralSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/ProjectSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/ModelsSettingsView.swift"
  - "agentic-factory/Features/Settings/Views/ConnectorsSettingsView.swift"
  - "agentic-factory/Features/Settings/Models/SettingsSection.swift"
  - "agentic-factory/Features/Settings/ViewModels/SettingsViewModel.swift"
  - "agentic-factory/Features/Settings/Components/SettingsSectionCardView.swift"
  - "agentic-factory/Features/Settings/Components/ThemeModePickerView.swift"
  - "agentic-factory/Features/Settings/Components/ConnectorsSettingsFormComponents.swift"
  - "agentic-factory/Features/Settings/Components/ModelsSettingsFormSectionView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.microvm-shadow"
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:runtime.cognitive-state-graph"
  - type: "IMPLEMENTS"
    target: "contract:sidebar.projects-conversations"
  - type: "IMPLEMENTS"
    target: "contract:runtime.llm-models"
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

# Module: Settings Modal Feature (`module:feature.detail-settings`)

> Presents the 80%-scaled modal settings sheet for configuring appearance, language, external IDEs, LLM model catalogs, and per-project resource settings.

## 1. Architectural Responsibility
- Implements the `Features` modal preferences coordinator (`SettingsModalView`) presented over the main window or deep-linked from a specific project row.
- Organizes navigation into extensible sidebar subgroups (`Settings`, dynamic `Projects`, and `Not in Project`) with a single centralized page header (`SettingsPageHeaderView`).
- Binds user changes directly to `ThemeManager`, `LanguageManager`, `AppProfileStoring`, `ModelCatalogStore`, and `MacOSKeychainService`.

## 2. Key Subsystems & Types
- **`SettingsModalView` & `SettingsViewModel`** — 80%-scaled modal container and `@MainActor @Observable` coordinator managing active section routing and dynamic project subgroups.
- **`SettingsSection` & `SettingsSidebarGroup`** — Open-Closed navigation models defining static tabs (`.general`, `.appearance`, `.models`, `.conversations`) and dynamic `.project(ProjectResourceConfig)` entries.
- **`AppearanceSettingsView` & `ThemeModePickerView`** — Configures theme mode (`.system`, `.light`, `.dark`), app language (`AppLanguage`), sidebar placement, and preferred external IDE (`ExternalIDEType`).
- **`ModelsSettingsView`** — Hosts `AppModelCatalogTableView` and API key editors for OpenAI, Anthropic, Google, and local Ollama/LM Studio endpoints.
- **`GeneralSettingsView`, `SettingsPageHeaderView` & `SettingsSectionCardView`** — Shared page header, card containers, and labeled preference rows.

## 3. Graph Relations
- **Implements / Exposes:** [[con-sidebar-projects-conversations]], [[con-runtime-llm-models]]
- **Depends On:** [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-domain]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

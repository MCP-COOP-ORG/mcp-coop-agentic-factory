---
version: "1.0"
project: "MCP Coop: Agentic Factory"
updated_at: "2026-10-31"
---

# Knowledge Graph Index (`MCP Coop: Agentic Factory`)

> **Retrieval Rule:** Read this index first (`50–80` lines). Then read **only** the `1–3` entity files directly relevant to your current task. Never bulk-load the entire `.context/` directory.

---

## 1. Architecture & Decisions (`entities/decisions/`)

| ID | File | Summary | Status |
| :--- | :--- | :--- | :--- |
| `decision:2026-10-29.foundation-architecture` | [`dec-2026-10-29-foundation-architecture.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/decisions/dec-2026-10-29-foundation-architecture.md) | 4-Layer Architecture, Swift 6 `@MainActor @Observable`, Zero Magic Numbers/Strings, Theme & Localization reactive engines, 70%/30% Workspace & Inspector split, 30%/70% vertical Workspace split, Segmented Tab Switchers, and Settings Modal. | `active` |

---

## 2. Core & Feature Modules (`entities/modules/`)

| ID | File | Layer | Summary | Status |
| :--- | :--- | :--- | :--- | :--- |
| `module:core.theme` | [`mod-core-theme.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-theme.md) | `Core` | `ThemeManager`, `ThemePalette`, `ThemeDimensions`, `ThemeTypography`, `AppDesignTokens`, `WarmGraphiteTheme`, `LightTheme`. | `active` |
| `module:core.localization` | [`mod-core-localization.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-localization.md) | `Core` | `LanguageManager` runtime bundle lookup (`en`, `ru`, `.system`), `AppLanguage`, `AppStrings`, `Localizable.xcstrings`. | `active` |
| `module:core.persistence` | [`mod-core-persistence.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-persistence.md) | `Core` | `AppProfileProviding`, `AppProfileStore` (`UserDefaults` persistence for theme, language, and sidebar layout), `AppStorageKeys`. | `active` |
| `module:core.navigation` | [`mod-core-navigation.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-navigation.md) | `Core` | `AppCommandActions`, `FocusedValues` bridge for macOS menu bar shortcuts (`⌘⌃S`, `⌘⇧S`, `⌘F`, `⌘,`). | `active` |
| `module:core.accessibility` | [`mod-core-accessibility.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-accessibility.md) | `Core` | `AppAccessibilityIDs` and `UITestTokens` for XCUITest and Accessibility hierarchy. | `active` |
| `module:core.components` | [`mod-core-components.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-components.md) | `Core` | Reusable UI primitives: `AppDivider`, `AppIconButton`, `AppColumnHeaderView`, `AppScrollEdgeFadeModifier`, `AppSegmentedTabPicker`, `AppSurfaceCardView`, `SidebarActionRowButton`. | `active` |
| `module:feature.sidebar` | [`mod-feature-sidebar.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-sidebar.md) | `Features` | Adaptive `SidebarView` (`expanded` 240–300pt & `compact` 52pt Mini-Rail), `SidebarPlacement` (`.leading`/`.trailing`), search bar, collapsible sections. | `active` |
| `module:feature.workspace` | [`mod-feature-workspace.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-workspace.md) | `Features` | Central `WorkspaceView` (70% width), `WorkspaceSplitView` (70%/30% horizontal coordinator), top tab switcher (`Pipeline`/`Harness`/`Context`), 30%/70% vertical split. | `active` |
| `module:feature.agent-output` | [`mod-feature-agent-output.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-agent-output.md) | `Features` / `Domain` / `Core` | Borderless `AgentOutputView` & `AgentOutputViewModel` (`30pt` top & bottom spacing), `ConversationMessage` (`Domain`), and shared `AppScrollEdgeFadeModifier` (`Core/Components`). | `active` |
| `module:feature.prompt-composer` | [`mod-feature-prompt-composer.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-prompt-composer.md) | `Features` / `Domain` / `Core` | Standalone `PromptComposerView` (`100pt...180pt` auto-growing card with scroll edge fade), `PromptNativeTextEditor`, `PromptAccessoryBarView` with Cursor-style circular `PromptVoiceButton` & `PromptSendButton`, `SpeechTranscribing` (`Domain`), and `SpeechAnalyzerService` (`Core/Speech`). | `active` |
| `module:feature.inspector` | [`mod-feature-inspector.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-inspector.md) | `Features` | Auxiliary `InspectorView` (30% width, min 200pt) with top segmented tab switcher (`Logs`/`Changes`/`Artifacts`) and `AppSurfaceCardView` container. | `active` |
| `module:feature.settings` | [`mod-feature-settings.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-settings.md) | `Features` | Modal `SettingsModalView` (80% parent window size, 20%/80% internal split), grouped navigation (`Settings`: `General`, `Appearance`; `Projects` with empty `…`; `Not in Project`: `Conversations`), theme/language pickers. | `active` |

---

## 3. Core Contracts (`entities/contracts/`)

| ID | File | Layer | Summary | Status |
| :--- | :--- | :--- | :--- | :--- |
| `contract:theme.palette` | [`con-theme-palette.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-theme-palette.md) | `Core` | `ThemePalette` protocol contract + `@Environment(\.theme)` injection rules. | `active` |
| `contract:persistence.profile` | [`con-profile-providing.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-profile-providing.md) | `Core` | `AppProfileProviding` protocol contract for dependency injection and isolated unit testing. | `active` |
| `contract:localization.catalog` | [`con-localization-catalog.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-localization-catalog.md) | `Core` | Bilingual (`en` + `ru`) `Localizable.xcstrings` & `AppStrings` contract. | `active` |

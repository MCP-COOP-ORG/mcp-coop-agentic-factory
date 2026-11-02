# MCP Coop: Agentic Factory — Context Index

> Entry point for the project's Graph-of-Thought (GoT) knowledge base. Read this file first before scanning the repository.

## Project Overview
**MCP Coop: Agentic Factory** is a native macOS 15+ SwiftUI application built with Swift 6 (`@MainActor` strict concurrency, `@Observable` state management, zero magic numbers/strings). It provides a three-panel IDE-style workspace:
1. **Sidebar** (expandable or compact mini-rail, movable to leading or trailing edge)
2. **Workspace** (70% width: top section sized to exactly 3 tiles, split into borderless centered scrollable `Agents` panel `250pt` + right multi-column `Pipeline` [`Hooks / MCP / Models`], `Harness` [`Rules / Skills / MCP / Hooks`], `Context` [`Context`] switcher with SF Symbol tab icons via borderless `WorkspaceTopColumnScaffoldView` and flat `AppInfoTileListView`; bottom flexible borderless `AgentOutputView` stream + auto-growing `PromptComposerView` with native voice input)
3. **Inspector** (30% width, min `200pt`: `Logs / Changes / Artifacts` switcher with isolated per-tab feature views and a configurable capsule sort/filter bar at the top of each tab)

## Active Architectural Decisions
- [[dec-2026-10-29-foundation-architecture]] — Foundation Clean Architecture, Token System (`ThemePalette`, `AppStrings`, `AppSymbols`, `AppAccessibilityIDs`), Pure `Domain/Models`, and Split Layout Proportions.

## Core Modules (`agentic-factory/Core`)
- [[mod-core-theme]] — Theme engine (`ThemeManager`), `ThemePalette` protocol (`statusSuccess`, `statusInfo`, `statusWarning`, `statusError`, `accentViolet`, `accentTeal`, `statusBadgeCutout`), zero-byte `ThemeDimensions` facade (`Common`, `Sidebar`, `Workspace`, `Tile`, `Prompt`, `Inspector`, `Settings`, `Preview`), zero-byte `ThemeTypography` (`changeStatusBadgeIcon = 18pt`, Info Tile typography), `AppSymbols`, `AppAnimations` (including flat tile state tokens and 45° pin angle), `WarmGraphiteTheme`, `LightTheme`.
- [[mod-core-localization]] — Runtime reactive localization (`LanguageManager`), `AppLanguage` (`.system`, `.english`, `.russian`), `AppStrings` (including non-translatable technical column headers `Hooks`, `MCP`, `Models`, `Rules / Skills`, `Context` and localized tile pin/info tooltips), and `Localizable.xcstrings`.
- [[mod-core-navigation-accessibility]] — Stable accessibility identifiers (`AppAccessibilityIDs`) synchronized with `UITestTokens`.
- [[mod-core-components]] — Reusable UI primitives (`AppColumnHeaderView`, `AppDivider`, `AppIconButton`, `AppInfoTileView`, `AppInfoTileListView`, `InfoTileKindStyle`, `AgentLogLevelStyle`, `AppInspectorScaffoldPrimitives`, `AppScrollEdgeFadeModifier`, `AppSegmentedTabPicker`, `AppPaletteSymbolView`, `AppSegmentedPickerConfig`, `SegmentedTabState`, `AppSortState`, `AppSurfaceCardView`, `AppTruncatedTextView`, `SidebarActionRowButton`).

## Feature Modules (`agentic-factory/Features` & `Domain`)
- [[mod-domain]] — Pure `Foundation` domain entities (`AgentActorModels`, `InfoTileDomainModels` (incl. `InfoTileKind`), `AgentLogModels`, `AgentChangeModels`, `AgentArtifactModels`, `ConversationMessageModels`, `SpeechTranscriptionModels`, `InspectorDomainModels`, `InspectorSampleCatalogs`).
- [[mod-feature-sidebar]] — Collapsible/expandable sidebar (`SidebarView`, `SidebarViewModel`) with compact mini-rail, leading/trailing placement, and keyboard commands (`SidebarFocusedValues`).
- [[mod-feature-workspace]] — Central 70% column (`WorkspaceSplitView`, `WorkspaceView`, `WorkspaceViewModel`, `WorkspaceAgentSession`, `WorkspaceSampleTileCatalog`, `WorkspaceTopAreaView`, `WorkspaceTopColumnScaffoldView`, `WorkspaceTopColumn`), agent conversation output stream (`AgentOutputView`, `AgentOutputViewModel`), and auto-expanding prompt composer with native `AVAudioEngine` + `SFSpeechRecognizer` voice dictation (`PromptComposerView`, `PromptComposerViewModel`, `SpeechAnalyzerService`).
- [[mod-feature-inspector]] — Auxiliary 30% column (`InspectorView`, `InspectorViewModel`) coordinating isolated tab features (`AgentLogs`, `AgentChanges`, `AgentArtifacts`) via shared `Core/Components/AppInspectorScaffoldPrimitives`.
- [[mod-feature-agent-logs]] — Isolated `Logs` inspector feature (`AgentLogsView`, `AgentLogsViewModel`, `AgentLogRowView`, `AgentLogsSortCriteria`).
- [[mod-feature-agent-changes]] — Isolated `Changes` inspector feature (`AgentChangesView`, `AgentChangesViewModel`, `AgentChangeDirectoryCardView`, `AgentChangedFileRowView`, `AgentChangesSortCriteria`).
- [[mod-feature-agent-artifacts]] — Isolated `Artifacts` inspector feature (`AgentArtifactsView`, `AgentArtifactsViewModel`, `AgentArtifactRowView`, `AgentArtifactsSortCriteria`).
- [[mod-feature-detail-settings]] — Modal settings window (`SettingsModalView`, `SettingsViewModel`) with `General`, `Appearance` (`ThemeModePickerView`, language selector), and `Conversations` sections.

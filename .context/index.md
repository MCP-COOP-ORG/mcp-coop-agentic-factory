# MCP Coop: Agentic Factory — Context Index

> Entry point for the project's Graph-of-Thought (GoT) knowledge base. Read this file first before scanning the repository.

## Project Overview
**MCP Coop: Agentic Factory** is a native macOS 15+ SwiftUI application built with Swift 6 (`@MainActor` strict concurrency, `@Observable` state management, zero magic numbers/strings). It provides a three-panel IDE-style workspace:
1. **Sidebar** (expandable or compact mini-rail, movable to leading or trailing edge)
2. **Workspace** (70% width: top 30% `Pipeline / Harness / Context` switcher, bottom 70% borderless `AgentOutputView` stream + auto-growing `PromptComposerView` with native voice input)
3. **Inspector** (30% width, min `200pt`: `Logs / Changes / Artifacts` switcher with isolated per-tab feature views and a configurable capsule sort/filter bar at the top of each tab)

## Active Architectural Decisions
- [[dec-2026-10-29-foundation-architecture]] — Foundation Clean Architecture, Token System (`ThemePalette`, `AppStrings`, `AppSymbols`, `AppAccessibilityIDs`), Pure `Domain/Models`, and Split Layout Proportions.

## Core Modules (`agentic-factory/Core`)
- [[mod-core-theme]] — Theme engine (`ThemeManager`), `ThemePalette` protocol, `ThemeDimensions`, `ThemeTypography`, `AppSymbols`, `AppAnimations`, `WarmGraphiteTheme`, `LightTheme`.
- [[mod-core-localization]] — Runtime reactive localization (`LanguageManager`), `AppLanguage` (`.system`, `.english`, `.russian`), `AppStrings`, and `Localizable.xcstrings`.
- [[mod-core-accessibility]] — Stable accessibility identifiers (`AppAccessibilityIDs`) synchronized with `UITestTokens`.
- [[mod-core-components]] — Reusable UI primitives (`AppColumnHeaderView`, `AppDivider`, `AppIconButton`, `AppScrollEdgeFadeModifier`, `AppSegmentedTabPicker`, `AppSegmentedPickerConfig`, `SegmentedTabState`, `AppSortState`, `AppSurfaceCardView`, `SidebarActionRowButton`).

## Feature Modules (`agentic-factory/Features` & `Domain`)
- [[mod-feature-sidebar]] — Collapsible/expandable sidebar (`SidebarView`, `SidebarViewModel`) with compact mini-rail, leading/trailing placement, and keyboard commands (`SidebarFocusedValues`).
- [[mod-feature-workspace]] — Central 70% column (`WorkspaceSplitView`, `WorkspaceView`, `WorkspaceViewModel`), agent conversation output stream (`AgentOutputView`, `AgentOutputViewModel`), and auto-expanding prompt composer with native `AVAudioEngine` + `SFSpeechRecognizer` voice dictation (`PromptComposerView`, `PromptComposerViewModel`, `SpeechRecognitionService`).
- [[mod-feature-inspector]] — Auxiliary 30% column (`InspectorView`, `InspectorViewModel`, `InspectorTabScaffoldView`, `LogsInspectorView`, `ChangesInspectorView`, `ArtifactsInspectorView`) with pure domain categories (`InspectorDomainModels`: `AgentLogLevel`, `WorkspaceChangeKind`, `AgentArtifactKind`) and capsule sort/filter bars.
- [[mod-feature-settings]] — Modal settings window (`SettingsModalView`, `SettingsViewModel`) with `General`, `Appearance` (`ThemeModePickerView`, language selector), and `Conversations` sections.

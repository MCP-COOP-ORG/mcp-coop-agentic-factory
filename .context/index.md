# `.context` — Agentic Knowledge Graph Index (`MCP Coop: Agentic Factory`)

> **Entry Point for AI Agents:** Read this file first before scanning the repository. Follow the progressive disclosure protocol in [`SCHEMA.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/SCHEMA.md).

## 1. Project Identity & Stack
* **Product:** `MCP Coop: Agentic Factory` (macOS native application)
* **Language & UI:** Swift 6 (`@MainActor` strict concurrency, `@Observable`), SwiftUI
* **Architecture:** Clean Architecture + Feature-Sliced Modular Structure (`Core/` + `Features/`)
* **Core Invariants:**
  * **SOLID / DRY / KISS**
  * **Zero Magic Numbers & Zero Magic Strings** (all dimensions in `ThemeDimensions`, strings in `AppStrings` + `Localizable.xcstrings`, symbols in `AppSymbols`, accessibility IDs in `AppAccessibilityIDs`)
  * **Bilingual Localization (`en` + `ru`)**: Automatic system language detection (`AppLanguage.system`) + instant reactive runtime switching via `LanguageManager`, persisted via `AppProfileStore`.

---

## 2. Knowledge Graph Map (Entities)

### Modules (`.context/entities/modules/`)
| Entity ID | Layer | Title & Responsibility | Node File |
| :--- | :--- | :--- | :--- |
| `module:app.shell` | App | Window root, `ContentView` split coordinator, macOS menu commands (`⌘⌃S`, `⌘⇧S`, `⌘F`) | [`mod-app-shell.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-app-shell.md) |
| `module:core.theme` | Core | `ThemePalette`, `ThemeDimensions`, `ThemeTypography`, `ThemeManager`, `AppProfileStore`, `WarmGraphiteTheme`, `LightTheme` | [`mod-core-theme.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-theme.md) |
| `module:core.localization` | Core | `LanguageManager`, `AppLanguage`, `AppStrings`, `Localizable.xcstrings`, `Info.plist` | [`mod-core-localization.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-localization.md) |
| `module:core.navigation-accessibility` | Core | `AppFocusedValues`, `SidebarCommandHandling`, `AppShortcuts`, `AppAccessibilityIDs` | [`mod-core-navigation-accessibility.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-navigation-accessibility.md) |
| `module:core.components` | Core | Reusable atomic UI components: `AppColumnHeaderView`, `AppIconButton`, `AppSegmentedTabPicker`, `SegmentedTabState`, `AppTabPlaceholderView`, `AppDivider`, `AppSurfaceCardView`, `SidebarActionRowButton` | [`mod-core-components.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-components.md) |
| `module:feature.sidebar` | Features | Adaptive Sidebar (`300pt` expanded / `52pt` compact Mini-Rail, left/right placement, search, collapsible sections) | [`mod-feature-sidebar.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-sidebar.md) |
| `module:feature.workspace` | Features | 70% `WorkspaceView` with unified header (leading `Workspace` title + centered `Pipeline/Harness/Context` tab switcher), internal 30%/70% (`min 220pt / 300pt`) vertical split, and mirrored horizontal layout | [`mod-feature-workspace.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-workspace.md) |
| `module:feature.inspector` | Features | Independent 30% (`minWidth: 200pt`) `InspectorView`, `InspectorViewModel` & `InspectorTab` (`Logs`, `Changes`, `Artifacts`) with capsule tab switcher and modular content inside `AppSurfaceCardView` | [`mod-feature-inspector.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-inspector.md) |
| `module:feature.detail-settings` | Features | `SettingsModalView` (20%/80% split modal with `GeneralSettingsView` & `AppearanceSettingsView`) | [`mod-feature-detail-settings.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-detail-settings.md) |
| `module:tests.suite` | Tests | Mirrored Unit (`agentic-factoryTests`) & UI (`agentic-factoryUITests`) test suites | [`mod-tests-suite.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-tests-suite.md) |

### Contracts (`.context/entities/contracts/`)
| Entity ID | Title | Node File |
| :--- | :--- | :--- |
| `contract:theme.palette` | `ThemePalette`, `ThemeDimensions` & `ThemeTypography` Design Token Contract | [`con-theme-palette.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-theme-palette.md) |
| `contract:localization.catalog` | `LanguageManager` & `AppStrings` Reactive Localization Contract | [`con-localization-catalog.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-theme-palette.md) |
| `contract:sidebar.commands` | `SidebarCommandHandling` & Keyboard Shortcut Routing Contract | [`con-sidebar-commands.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-sidebar-commands.md) |

### Architectural Decisions (`.context/entities/decisions/`)
| Entity ID | Status | Title | Node File |
| :--- | :--- | :--- | :--- |
| `decision:2026-10-29.foundation-architecture` | `active` | Foundation Architecture: Zero Magic Tokens, Mini-Rail Split View, Reactive i18n, Profile Persistence & Settings | [`dec-2026-10-29-foundation-architecture.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/decisions/dec-2026-10-29-foundation-architecture.md) |

---

## 3. Topology Diagram

```mermaid
graph TD
    AppShell["module:app.shell"] --> Sidebar["module:feature.sidebar"]
    AppShell --> Workspace["module:feature.workspace"]
    AppShell --> Inspector["module:feature.inspector"]
    AppShell --> DetailSettings["module:feature.detail-settings"]
    AppShell --> CoreTheme["module:core.theme"]
    AppShell --> CoreLoc["module:core.localization"]
    AppShell --> CoreNav["module:core.navigation-accessibility"]

    Sidebar --> CoreComp["module:core.components"]
    Sidebar --> CoreTheme
    Sidebar --> CoreLoc
    Sidebar --> CoreNav

    Workspace --> CoreComp
    Workspace --> CoreTheme
    Workspace --> CoreLoc
    Workspace --> CoreNav

    Inspector --> CoreComp
    Inspector --> CoreTheme
    Inspector --> CoreLoc
    Inspector --> CoreNav

    DetailSettings --> CoreComp
    DetailSettings --> CoreTheme
    DetailSettings --> CoreLoc
    DetailSettings --> CoreNav

    Tests["module:tests.suite"] -.->|TESTED_BY| CoreTheme
    Tests -.->|TESTED_BY| CoreLoc
    Tests -.->|TESTED_BY| Sidebar
    Tests -.->|TESTED_BY| Workspace
    Tests -.->|TESTED_BY| Inspector
    Tests -.->|TESTED_BY| DetailSettings
```

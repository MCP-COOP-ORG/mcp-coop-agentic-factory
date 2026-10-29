---
id: "graph:index"
entityType: "GraphIndex"
version: "1.0.0"
project: "agentic-factory"
updated_at: "2026-10-29"
schema_ref: ".context/SCHEMA.md"
---

# Context Graph Map (`agentic-factory`)

> **Active Stack Tags:** `global, macos, swift, swiftui`
> **Graph Schema & Mutation Protocol:** [`SCHEMA.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/SCHEMA.md)

## Agent Traversal Protocol (Read First)
1. **Orient via Graph:** Start every task by reading this `index.md` to identify relevant `Module`, `Contract`, and `DecisionLog` nodes before scanning raw source files.
2. **Selective Retrieval:** Traverse only the nodes connected to your task scope.
3. **Keep Graph Synced:** Whenever adding/moving/deleting files, protocols, or architectural decisions, update the corresponding node and `index.md` according to [`SCHEMA.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/SCHEMA.md).

---

## 1. Topology Overview

```mermaid
graph TD
    AppShell["module:app.shell"] --> Sidebar["module:feature.sidebar"]
    AppShell --> DetailSettings["module:feature.detail-settings"]
    AppShell --> CoreTheme["module:core.theme"]
    AppShell --> CoreLoc["module:core.localization"]
    AppShell --> CoreNav["module:core.navigation-accessibility"]

    Sidebar --> Domain["module:domain"]
    Sidebar --> CoreComp["module:core.components"]
    Sidebar --> ConNav["contract:navigation.sidebar-command-handling"]
    Sidebar --> ConTheme["contract:theme.palette"]
    Sidebar --> ConLoc["contract:localization.catalog"]

    DetailSettings --> CoreComp
    DetailSettings --> ConTheme
    DetailSettings --> ConLoc

    CoreTheme --> ConTheme
    CoreLoc --> ConLoc
    CoreNav --> ConNav
```

---

## 2. Architectural Modules (`.context/entities/modules/`)

| Node ID | Layer | Node File | Summary |
| :--- | :--- | :--- | :--- |
| `module:app.shell` | `AppShell` | [`mod-app-shell.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-app-shell.md) | App entry point, `RootSplitView`, toolbar, and root environment injection. |
| `module:core.theme` | `Core` | [`mod-core-theme.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-theme.md) | `ThemeManager`, palettes (`WarmGraphite`, `Light`), dimensions, typography, `AppSymbols`, `AppAnimations`. |
| `module:core.localization` | `Core` | [`mod-core-localization.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-localization.md) | `LanguageManager`, `AppLanguage`, `AppStrings`, `Localizable.xcstrings` (`en`/`ru`). |
| `module:core.navigation-accessibility` | `Core` | [`mod-core-navigation-accessibility.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-navigation-accessibility.md) | `FocusedValues`, `SidebarCommandHandling`, `AppShortcuts`, `AppAccessibilityIDs`. |
| `module:core.components` | `Core` | [`mod-core-components.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-core-components.md) | Reusable atomic SwiftUI components (`AppDivider`, `AppIconButton`). |
| `module:feature.sidebar` | `Features` | [`mod-feature-sidebar.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-sidebar.md) | Adaptive sidebar (300pt expanded / 52pt mini-rail, left/right placement, search, sections). |
| `module:feature.detail-settings` | `Features` | [`mod-feature-detail-settings.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-feature-detail-settings.md) | `DetailView` workspace and scalable 2-column `SettingsModalView` sheet. |
| `module:domain` | `Domain` | [`mod-domain.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-domain.md) | Pure business domain ring (`Domain/Models`) with zero UI framework coupling. |
| `module:tests.suite` | `Tests` | [`mod-tests-suite.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/modules/mod-tests-suite.md) | Mirrored Unit (`Swift Testing`) and UI (`XCUITest`) verification suites. |

---

## 3. Contracts & Interfaces (`.context/entities/contracts/`)

| Node ID | Layer | Node File | Summary |
| :--- | :--- | :--- | :--- |
| `contract:theme.palette` | `Core` | [`con-theme-palette.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-theme-palette.md) | `ThemePalette` protocol, `ThemeDimensions`, `ThemeTypography`, and `@Environment(\.theme)`. |
| `contract:navigation.sidebar-command-handling` | `Core` | [`con-sidebar-command-handling.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-sidebar-command-handling.md) | `SidebarCommandHandling`, `FocusedValues.sidebarCommandHandler`, `AppShortcuts`, `AppAccessibilityIDs`. |
| `contract:localization.catalog` | `Core` | [`con-localization-catalog.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/contracts/con-localization-catalog.md) | Semantic key rules for `Localizable.xcstrings` and typed `AppStrings` access. |

---

## 4. Architectural Decisions (`.context/entities/decisions/`)

| Node ID | Date | Node File | Decisions Included |
| :--- | :--- | :--- | :--- |
| `decision:2026-10-29.foundation-architecture` | `2026-10-29` | [`dec-2026-10-29-foundation-architecture.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/entities/decisions/dec-2026-10-29-foundation-architecture.md) | `DEC-2026-10-29-01`..`05`: Clean Architecture & Zero-Hardcode, Custom `RootSplitView`, Hybrid Localization (`en`/`ru`), Responder-Chain DIP, Mirrored Testing. |

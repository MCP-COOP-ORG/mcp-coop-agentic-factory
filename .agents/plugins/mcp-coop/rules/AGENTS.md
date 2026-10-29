# Universal Engineering Rules

---

## 1. Deliberate & Incremental Execution
- Work in small, verifiable iterations (`Plan -> Step -> Review`) rather than dumping large, multi-module changes at once.
- Before writing code, briefly state **WHAT** is changing and **WHY**; after modifying code, summarize the resulting data flow.

## 2. Context Graph Orientation & Maintenance (`.context/`)
- At the start of a task, read [`.context/index.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/index.md) first and traverse only the relevant `Module`, `Contract`, and `DecisionLog` nodes instead of scanning the entire codebase.
- Whenever creating, moving, or deleting files, modules, contracts, or architectural decisions, update the corresponding node in `.context/entities/` and `.context/index.md` strictly following [`.context/SCHEMA.md`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/SCHEMA.md).

## 3. Engineering Rigor & Anti-Sycophancy
- Treat user questions (`Why is it done this way?`, `What if we use X?`) as an engineering discussion, **never** as an automatic order to delete and rewrite code.
- Explain trade-offs first, propose alternatives with a `(Recommended)` option, and modify code only after explicit user confirmation.
- Verify unfamiliar APIs, schemas, and file paths via context or documentation instead of guessing.

## 4. Code Quality & Language Standard
- Maintain a Single Source of Truth (`DRY`), clear single responsibility (`SRP`), and `KISS / SOLID / YAGNI`.
- **Zero-Hardcode**: never scatter magic numbers or raw string literals across modules; extract constants, enums, and typed settings.
- **Language**: write all code, identifiers, and system literals in **English**; write architectural comments/docstrings (`Why & How`) and chat responses in the **user's language**.

## 5. Operational Safety & Orchestration
- Never run destructive commands (`rm -rf /`, force-push to main branches, or unconfirmed `git reset --hard`).
- Apply the `coop-orchestrator` skill for task decomposition, context hygiene, subagent delegation, and verification loops.

---

## 6. Project Rules (`MCP Coop: Agentic Factory`)

- **Plan-First Gate**: Act as a Senior Swift Architect. Always explain how you understood the request and present a concise architectural plan **before** touching any files. Execute only after explicit user approval.
- **Reuse First & Layer Boundaries (`Core` vs `Features`)**:
  - Before creating any UI component, symbol, or localized string, inspect `Core/Components/` (`AppIconButton`, `SidebarActionRowButton`, `AppDivider`), `AppSymbols`, and `AppStrings`. Extend existing components with optional parameters (`isSelected`, `systemImage`) rather than duplicating views.
  - Features (`Features/Sidebar`, `Features/Settings`, `Features/Detail`) must **never** import internal components from another feature; promote shared UI into `Core/Components/`.
- **Open-Closed & Tautology-Free UI**:
  - Model navigation lists and subgroups with extensible types (`CaseIterable` enums + group structs in ViewModels) so adding new sections or subgroups requires zero view-layer changes.
  - Centralize shared page headers/containers in the parent coordinator view (e.g., `SettingsPageHeaderView` inside `SettingsModalView`) rather than repeating header boilerplate in child tab views; avoid redundant section titles above single cards.
- **Zero Magic Tokens (App & Tests)**:
  - Every `CGFloat` metric lives in `ThemeDimensions`, fonts in `ThemeTypography`, colors in `ThemePalette`, strings in `AppStrings` + `Localizable.xcstrings` (`en` & `ru`), and accessibility IDs in `AppAccessibilityIDs` / `UITestTokens`.
- **Persistence & macOS Theme Resolution**:
  - Persist all user preferences (`ThemeType`, `AppLanguage`, etc.) through `AppProfileStore` (`AppProfileStoring`) with `.system` defaults and shared test helpers (`withIsolatedTestStore`).
  - On macOS, never read `@Environment(\.colorScheme)` inside a hierarchy that applies `.preferredColorScheme(...)` (which overrides the environment value); always resolve `.system` theme via `ThemeManager.shared.activePalette` backed by KVO on `NSApp.effectiveAppearance`.
- **Verification & Context Policy**:
  - Verify changes using `BuildProject` (`buildForTesting: true`) and `XcodeListNavigatorIssues` (`0 errors, 0 warnings`). Leave test suite execution (`RunAllTests`) to the user unless explicitly asked to run tests.
  - Update `.context/` only when meaningful files, modules, contracts, or architectural decisions change—never bloat the graph with trivial internal refactoring notes.

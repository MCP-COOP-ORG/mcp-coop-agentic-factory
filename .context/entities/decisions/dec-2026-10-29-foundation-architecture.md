---
id: "decision:2026-10-29.foundation-architecture"
entityType: "DecisionLog"
title: "2026-10-29 Foundation Architecture & macOS Engineering Decisions"
layer: "CrossCutting"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "clean-architecture", "localization", "testing"]
source_files:
  - "agentic-factory/ContentView.swift"
  - "agentic-factory/Localizable.xcstrings"
  - "agentic-factory/Info.plist"
decisions:
  - id: "DEC-2026-10-29-01"
    title: "Clean Architecture Rings, Strict SRP & Zero-Hardcode Policy"
    status: "active"
  - id: "DEC-2026-10-29-02"
    title: "Custom RootSplitView over Native NavigationSplitView"
    status: "active"
  - id: "DEC-2026-10-29-03"
    title: "Hybrid Reactive Localization (Xcode String Catalog + LanguageManager)"
    status: "active"
  - id: "DEC-2026-10-29-04"
    title: "Responder-Chain Decoupling via FocusedValues & SidebarCommandHandling"
    status: "active"
  - id: "DEC-2026-10-29-05"
    title: "Mirrored Unit & Deterministic XCUITest Strategy"
    status: "active"
relations: []
---

# Architectural Decision Log — `2026-10-29` (Foundation & App Shell)

Consolidated record of core architectural decisions established on `2026-10-29` for `MCP Coop: Agentic Factory`.

---

## `DEC-2026-10-29-01`: Clean Architecture Rings, Strict SRP & Zero-Hardcode Policy
* **Date:** `2026-10-29` | **Status:** `active`
* **Context:** Prevent "God files" and cross-layer leakage as the macOS app scales.
* **Decision:**
  1. Partition codebase into strict rings: `AppShell` (root window), `Core` (infrastructure: `Theme`, `Localization`, `Navigation`, `Accessibility`, `Components`), `Domain` (pure business models/protocols, zero SwiftUI coupling), and `Features` (`Sidebar`, `Detail`, `Settings`).
  2. Enforce **Zero Magic Strings / Zero Magic Numbers**:
     * Visual symbols & animations live in [`AppDesignTokens.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/AppDesignTokens.swift).
     * Layout dimensions & typography live in [`ThemePalette.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Theme/Models/ThemePalette.swift).
     * Localized strings live exclusively in [`AppStrings.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Models/AppStrings.swift).
     * Accessibility identifiers live in [`AppAccessibilityIDs.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift).
     * Keyboard shortcuts & responder contracts live in [`AppFocusedValues.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift).

---

## `DEC-2026-10-29-02`: Custom `RootSplitView` over Native `NavigationSplitView`
* **Date:** `2026-10-29` | **Status:** `active`
* **Context:** macOS native `NavigationSplitView` restricts collapsing into a 52pt icon-only Mini-Rail and cannot dynamically flip the sidebar between the leading (left) and trailing (right) window edges at runtime without AppKit layout glitches.
* **Decision:** Implement a custom `HStack(spacing: 0)` inside `RootSplitView` ([`ContentView.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/ContentView.swift)) driven by `SidebarViewModel.mode` (`.expanded` 300pt vs `.compact` 52pt) and `SidebarViewModel.placement` (`.leading` vs `.trailing`).

---

## `DEC-2026-10-29-03`: Hybrid Reactive Localization (`Localizable.xcstrings` + `LanguageManager`)
* **Date:** `2026-10-29` | **Status:** `active`
* **Context:** The app must follow the macOS system language by default (`en` / `ru`), properly declare all supported languages in Mac App Store metadata, and allow instant in-app language switching from Settings without restarting the app.
* **Decision:**
  1. Store all translations in Xcode's String Catalog [`Localizable.xcstrings`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Localizable.xcstrings) and declare `CFBundleLocalizations = [en, ru]` in [`Info.plist`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Info.plist).
  2. Resolve all UI strings through `@MainActor @Observable final class LanguageManager` ([`LanguageManager.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Manager/LanguageManager.swift)), which defaults to `AppLanguage.system` (`Bundle.main`) and dynamically switches to the target `.lproj` bundle and injects `.environment(\.locale, activeLocale)` when overridden.

---

## `DEC-2026-10-29-04`: Responder-Chain Decoupling via `FocusedValues` & `SidebarCommandHandling`
* **Date:** `2026-10-29` | **Status:** `active`
* **Context:** macOS menu commands (`⌘F`, `⌘N`, `⌘⌃S`) and detail-pane background clicks need to interact with the active window's sidebar search without tight coupling between `Core` / `DetailView` and `SidebarViewModel`.
* **Decision:** Define the `@MainActor protocol SidebarCommandHandling` and `@Entry var sidebarCommandHandler` in [`AppFocusedValues.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Navigation/AppFocusedValues.swift) (Dependency Inversion Principle).

---

## `DEC-2026-10-29-05`: Mirrored Unit & Deterministic XCUITest Strategy
* **Date:** `2026-10-29` | **Status:** `active`
* **Context:** Ensure Swift 6 strict concurrency compliance in tests and prevent host-machine locale settings from breaking UI tests.
* **Decision:**
  1. Mirror the main app folder hierarchy inside `agentic-factoryTests` and `agentic-factoryUITests`.
  2. Annotate Swift Testing `@Suite` structs that access `@MainActor` tokens with `@MainActor`.
  3. Launch `XCUIApplication` in UI tests with `["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]` and query elements via `AppAccessibilityIDs` (`UITestTokens`).

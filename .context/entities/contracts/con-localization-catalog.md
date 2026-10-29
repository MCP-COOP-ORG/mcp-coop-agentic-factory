---
id: "contract:localization.catalog"
entityType: "Contract"
title: "AppStrings & Localizable.xcstrings Localization Contract"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "localization", "xcstrings"]
source_files:
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
  - "agentic-factory/Core/Localization/Manager/LanguageManager.swift"
  - "agentic-factory/Localizable.xcstrings"
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: `LocalizationCatalog` (`contract:localization.catalog`)

## Purpose
Defines how all user-facing strings and tooltips are keyed in `Localizable.xcstrings`, resolved by `LanguageManager`, and exposed as strongly typed properties on `AppStrings`.

## Invariants & Rules
1. **Semantic Dot-Notation Keys:** All keys in [`Localizable.xcstrings`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Localizable.xcstrings) follow `<domain>.<element>.<attribute>` (`detail.emptyPrompt`, `sidebar.newConversation.title`, `toolbar.expandSidebar.tooltip`, `settings.title`, `theme.system.title`, `language.system.title`).
2. **Typed Access Only:** Views and ViewModels NEVER call `String(localized:)` with raw string literals; they read `@MainActor public enum AppStrings` ([`AppStrings.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Models/AppStrings.swift)).
3. **No Technical IDs in `AppStrings`:** Non-localized enum raw values belong to their respective domain/core enums (`ThemeType`, `AppLanguage`), never in `AppStrings`.

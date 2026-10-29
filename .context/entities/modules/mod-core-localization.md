---
id: "module:core.localization"
entityType: "Module"
title: "Core Localization & String Catalog"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "localization", "xcstrings", "i18n", "persistence"]
source_files:
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Localization/Manager/LanguageManager.swift"
  - "agentic-factory/Core/Localization/Models/AppLanguage.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
  - "agentic-factory/Localizable.xcstrings"
  - "agentic-factory/Info.plist"
relations:
  - type: "EXPOSES"
    target: "contract:localization.catalog"
  - type: "IMPLEMENTS"
    target: "contract:localization.catalog"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Core.Localization` (`module:core.localization`)

## Responsibility
Manages multi-language localization (`en`, `ru`) with automatic macOS system language detection (`AppLanguage.system`) by default, profile persistence via `AppProfileStore`, and instant in-app runtime switching via `LanguageManager`.

## Key Types & Resources
* [`LanguageManager`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Manager/LanguageManager.swift#L14-L74) — `@MainActor @Observable` manager resolving `activeLocale`, `activeBundle`, and localized strings while persisting `currentLanguage` via `AppProfileStoring`.
* [`AppLanguage`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Models/AppLanguage.swift#L14-L38) — Enum (`.system`, `.english`, `.russian`) with BCP 47 identifiers.
* [`AppStrings`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Localization/Models/AppStrings.swift#L13-L250) — Centralized strongly typed UI strings and tooltips.
* [`Localizable.xcstrings`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Localizable.xcstrings) & [`Info.plist`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Info.plist) — String Catalog and App Store Connect bundle localization declarations.

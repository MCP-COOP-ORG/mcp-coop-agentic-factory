---
id: "module:core.localization"
entityType: "Module"
title: "Live Localization Engine"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["language-manager", "xcstrings", "bcp47", "locale-bundle", "i18n"]
source_files:
  - "agentic-factory/Core/Localization/Manager/LanguageManager.swift"
  - "agentic-factory/Core/Localization/Models/AppLanguage.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+MCPConnectors.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+ModelsRateLimit.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+AtMentions.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+AtMentionsRuntime.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+SlashCommands.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+WorkspaceTrust.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+LocalPermissions.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+MicroVMShadow.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+BrowserSandbox.swift"
  - "agentic-factory/Localizable.xcstrings"
  - "agentic-factory/Info.plist"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.hardened-browser"
  - type: "IMPLEMENTS"
    target: "contract:runtime.microvm-shadow"
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "EXPOSES"
    target: "contract:localization.catalog"
  - type: "IMPLEMENTS"
    target: "contract:localization.catalog"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Live Localization Engine (`module:core.localization`)

> Manages English and Russian localization catalogs, automatic macOS language resolution, and instant in-app locale switching without requiring an application restart.

## 1. Architectural Responsibility
- Provides the `Core` localization engine and centralized string token catalog for all UI labels, tooltips, and format strings.
- Resolves `AppLanguage.system` against macOS preferred languages (`Locale.preferredLanguages`), updates `activeLocale` and `activeBundle` reactively, and persists user overrides via `AppProfileStoring`.
- Guarantees 100% key parity between English (`en`) and Russian (`ru`) in `Localizable.xcstrings` with zero raw string literals in views.

## 2. Key Subsystems & Types
- **`LanguageManager`** — `@MainActor @Observable` service resolving the active `Locale` and `.lproj` resource bundle while persisting language selection.
- **`AppLanguage`** — Strongly typed language enumeration (`.system`, `.english`, `.russian`) with BCP 47 locale identifiers and display titles.
- **`AppStrings`** — Single Source of Truth namespace exposing localized strings, parameterized formatters, and accessibility labels across all domains.
- **`Localizable.xcstrings` & `Info.plist`** — Xcode String Catalog and bundle localization metadata declaring supported English and Russian translations.
- **`AppStrings` (Subagent Strings & Accessibility)** — Dual-locale English and Russian strings for subagent roles, lifecycle states, and control cards conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-localization-catalog]], [[con-runtime-subagent-orchestration]]
- **Depends On:** None
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]

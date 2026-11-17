---
id: "contract:localization.catalog"
entityType: "Contract"
title: "Live Localization Catalog"
layer: "Core"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-07"
superseded_by: null
tags: ["localization", "xcstrings", "bcp47", "live-locale", "string-catalog"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: Live Localization Catalog (`contract:localization.catalog`)

> Governs strongly typed localization keys in `AppStrings`, bilingual English and Russian translations in `Localizable.xcstrings`, and live in-app locale switching without restart.

## 1. Scope & Architectural Invariants
- Centralizes every user-facing title, label, placeholder, status message, and tooltip in `Core/Localization` behind `@MainActor public enum AppStrings`.
- Prohibits raw string literals and direct `String(localized:)` calls in `Features` and `AppShell`, ensuring 100% compile-time key safety and bilingual (`en` and `ru`) coverage.
- Resolves active BCP-47 language bundles reactively through `LanguageManager.shared` backed by `AppProfileStore.language` (`.system`, `.english`, `.russian`).

## 2. Acceptance Criteria
- **`C-1` (Semantic Dot-Notation Keys):** Requires all keys in `Localizable.xcstrings` to follow `<domain>.<element>.<attribute>` naming (`sidebar.*`, `workspace.*`, `inspector.*`, `settings.*`, `theme.*`, `language.*`).
- **`C-2` (Strongly Typed `AppStrings` Accessor Catalog):** Exposes every localized string and parameterized format helper as a static property or method on `AppStrings`, routed through `LanguageManager.shared.localizedString(forKey:)`.
- **`C-3` (Live Locale Resolution Without Restart):** Observes `LanguageManager.shared.currentLocale` and bundle overrides so switching between `System`, `English`, and `Русский` in `Settings -> Appearance` updates the entire macOS window hierarchy immediately.
- **`C-4` (Separation of Technical Identifiers):** Keeps persistence raw values, accessibility identifiers, and wire protocol keys inside their respective `Domain` or `Core` token enums, never inside `AppStrings`.

## 3. Key Protocols & Domain Types
- **`AppStrings`** — Main-actor static namespace providing strongly typed localized strings and interpolated formatters for all UI layers.
- **`LanguageManager`** — Observable singleton resolving `AppLanguage` preferences into the active `Locale` and `.lproj` bundle for instant in-app translation lookup.
- **`AppLanguage`** — Persistable enum (`.system`, `.english`, `.russian`) defining BCP-47 language codes and localized display titles.

## 4. Participating Graph Nodes
- **Modules:** [[mod-core-localization]], [[mod-app-shell]], [[mod-feature-sidebar]], [[mod-feature-workspace]], [[mod-feature-inspector]], [[mod-feature-detail-settings]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]]

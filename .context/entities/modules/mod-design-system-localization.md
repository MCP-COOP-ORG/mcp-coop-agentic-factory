---
id: "mod:design-system.localization"
entityType: "Module"
title: "DesignSystem — Localization"
summary: "Centralized bilingual EN/RU Localizable.xcstrings catalog, live BCP-47 LanguageManager, and typed AppStrings namespaces including domain error mappers."
layer: "Presentation"
status: "active"
updated_at: "2026-12-09"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["bilingual-catalog", "live-localization", "error-mapping"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+ActivityLogs.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+BrowserHorizon.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Chat.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+ContextGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+DesignSystem.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Diagnostics.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+DomainErrors.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+DomainErrorsSystemFallbacks.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+EvalCases.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Feedback.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Harness.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+ModelReadiness.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+ModelsAndMCP.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Orchestration.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+PipelineSlots.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Projects.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+PromptComposer.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+RuntimeDiagnostics.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Settings.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SettingsShortcuts.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SettingsUnified.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Shell.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SlashAndAtMentions.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SourceControl.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SquadHandoffs.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+SubagentsAndSandbox.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Telemetry.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Terminal.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+Updates.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+WorkspaceAndSettingsDomain.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+ZeroTrustSandbox.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/DSRelativeTimeFormatter.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/LanguageManager.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/ActivityLogAndErrorLocalizationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/ChatDesignPrimitivesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/LanguageManagerAndDiagnosticsLocalizationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/SquadHandoffsDesignSystemTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/TelemetryDesignSystemTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/ThemeAndWorkbenchLayoutTests.swift"
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/EvalCasesSettingsAndDiagnosticsUITests.swift"
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/ModelReadinessSettingsUITests.swift"
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/TelemetryChartThemeMapperTests.swift"
  - "UITests/Suites/OrchestrationDeckUITests.swift"
relations: []
---
# DesignSystem — Localization

Centralized bilingual EN/RU Localizable.xcstrings catalog, live BCP-47 LanguageManager, and typed AppStrings namespaces including domain error mappers.

## 1. Architectural Role
- Resolves English, Russian, or System locale bundles dynamically from Bundle.module without restarting the application.
- Provides strongly typed `AppStrings` wrappers for every UI domain, including squad lifecycle, handoff blackboard (`AppStrings.SquadHandoffs`), and exhaustive translations of `Domain/Errors` and `RuntimeDiagnosticCode`.

## 2. Hard Invariants & Boundaries
- Enforces 100% EN/RU key parity in Localizable.xcstrings; forbids secondary string catalogs in Feature* targets, Bundle.main calls, or unlocalized error dumps.

## 3. State & Data Rules
- LanguageManager tracks the active locale bundle override on the main actor.

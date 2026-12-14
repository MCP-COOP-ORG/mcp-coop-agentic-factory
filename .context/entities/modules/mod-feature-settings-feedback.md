---
id: "mod:feature-settings.feedback"
entityType: "Module"
title: "FeatureSettings — Feedback"
summary: "Toolbar entry button and native modal sheet for submitting MCP COOP in-app feedback with optional screenshots and diagnostics."
layer: "Features"
status: "active"
updated_at: "2026-12-14"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["feedback", "modal-sheet"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Feedback/FeedbackModalSheetView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Feedback/ToolbarFeedbackButtonView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Feedback

Provides the native in-app feedback entry point in the workbench header (`ToolbarFeedbackButtonView`) and the modal submission sheet (`FeedbackModalSheetView`).

## 1. Architectural Role
- Presents a low-friction in-app feedback form with category selection (`FeedbackCategory`), message validation, optional contact, optional screenshot attachment, and transparent environment diagnostics preview.
- Routes all submission, diagnostics collection, screenshot picking, and clipboard reading exclusively through `SettingsStore.feedbackPort` (`FeedbackActionPort`).

## 2. Hard Invariants & Boundaries
- Pure SwiftUI over `DesignSystem` primitives (`DSModalFrame`, `DSButtonStyle`, `DSButtonLabel`, `ThemePalette`, `AppStrings.Feedback`); zero `AppKit`, `URLSession`, `PlatformServices`, or `Engine*` imports.
- Never embeds or accesses email provider credentials; network delivery and rate limiting stay isolated in `PlatformServices` and the external Cloudflare Worker proxy.

## 3. State & Data Rules
- Draft fields (`category`, `message`, `contact`, `includeDiagnostics`, `screenshot`) live in local view `@State` for the lifetime of the modal sheet and reset on dismissal.
- Validation ceilings (`FeedbackLimits`) are sourced from `Domain` SSOT; optional reply contact persistence flows through `FeedbackActionPort.loadSavedContact` and `saveContact`.

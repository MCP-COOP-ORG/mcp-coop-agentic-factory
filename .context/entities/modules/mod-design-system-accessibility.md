---
id: "mod:design-system.accessibility"
entityType: "Module"
title: "DesignSystem — Accessibility"
summary: "Hierarchical AppAccessibilityIDs registry, centralized AppShortcuts keyboard bindings, and responder-chain FocusedValues contracts."
layer: "Presentation"
status: "active"
updated_at: "2026-11-30"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["accessibility-ids", "keyboard-shortcuts", "focus-routing"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Chat.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+DesignSystem.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Diagnostics.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Harness.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Orchestration.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Projects.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+PromptComposer.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Settings.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Shell.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+SourceControl.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs+Terminal.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppAccessibilityIDs.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/Accessibility/AppShortcutsAndFocus.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/AppAccessibilityIDsIntegrityTests.swift"
  - "Packages/AgenticFactoryKit/Tests/DesignSystemTests/StringCatalogParityTests.swift"
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/FeatureLocalizationAndAccessibilityTests.swift"
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/FeatureSourceControlAndTerminalBehaviorTests.swift"
  - "UITests/Screens/ChatAndComposerScreen.swift"
  - "UITests/Screens/DevToolsAndDiagnosticsScreen.swift"
  - "UITests/Screens/OrchestrationDeckScreen.swift"
  - "UITests/Screens/SettingsAndModalsScreen.swift"
  - "UITests/Screens/ShellAndProjectsScreen.swift"
  - "UITests/Suites/DevToolsAndDiagnosticsUITests.swift"
  - "UITests/Suites/FullWorkbenchTourUITest.swift"
  - "UITests/Suites/SettingsAndModalsUITests.swift"
  - "UITests/Suites/ShellAndProjectsUITests.swift"
  - "UITests/Suites/SmokeLaunchUITest.swift"
  - "UITests/Support/UITestAccessibilityIDs.swift"
relations: []
---
# DesignSystem — Accessibility

Hierarchical AppAccessibilityIDs registry, centralized AppShortcuts keyboard bindings, and responder-chain FocusedValues contracts.

## 1. Architectural Role
- Provides deterministic scopedID selectors for chat, composer, projects, orchestration, diagnostics, source control, terminal, settings, and WorkbenchShell slots.
- Defines conflict-free keyboard shortcuts and layout-agnostic FocusedValues protocols shared between menu commands, Feature* views, and XCUITest suites.

## 2. Hard Invariants & Boundaries
- All UI identifiers must be constructed through AppAccessibilityIDs.scopedID; manual string concatenation or raw selector literals inside feature views are forbidden.

## 3. State & Data Rules
- Pure constant namespaces and focus-entry value keys with zero business store coupling.

---
id: "mod:feature-settings.updates"
entityType: "Module"
title: "FeatureSettings — Updates"
summary: "Toolbar update pill and release popover UI for background Sparkle 2 updates."
layer: "Features"
status: "active"
updated_at: "2026-12-14"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["updates", "toolbar-popover"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Updates/ToolbarUpdatePillView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureSettings — Updates

Native `DesignSystem` toolbar pill and release popover surfacing background `Sparkle 2` update availability, download/extraction progress, and 1-click relaunch installation.

## 1. Architectural Role
- Renders `ToolbarUpdatePillView` in the trailing slot of `WorkbenchHeaderBar` next to the Settings icon.
- Presents a `DSPopoverContainer` with release summary, channel badge, 1-click restart action, and localized `mcpcoop.org` changelog link.

## 2. Hard Invariants & Boundaries
- Pure `@MainActor` SwiftUI over `SettingsStore`, `AppStrings.Updates`, and `DesignSystem`; zero `AppKit`, `Sparkle`, or `Engine*` imports.
- Remains hidden (`EmptyView`) when `AppUpdateStatus.showsToolbarPill` is `false` so the toolbar stays uncluttered when up to date.

## 3. State & Data Rules
- Reads `appUpdateStatus` and `currentAppVersion` from `@Environment(SettingsStore.self)` and delegates all intents (`installReadyAppUpdate`, `downloadAvailableAppUpdate`, `dismissAppUpdate`, `skipAppUpdate`, `openAppChangelog`) back to `SettingsStore`.

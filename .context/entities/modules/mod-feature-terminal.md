---
id: "mod:feature-terminal"
entityType: "Module"
title: "Feature Terminal"
summary: "Integrated PTY login-shell terminal widget isolating SwiftTerm behind an idempotent session pool synchronized with DesignSystem themes."
layer: "Features"
status: "active"
updated_at: "2026-11-30"
unit: "FeatureTerminal"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: ["SwiftTerm"]
tags: ["integrated-terminal", "pty-pool", "terminal-bridge"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureTerminal/Pool/TerminalSessionPool.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureTerminal/Views/WorkspaceTerminalWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# Feature Terminal

Integrated PTY login-shell terminal widget isolating SwiftTerm behind an idempotent session pool synchronized with DesignSystem themes.

## 1. Architectural Role
- Exports `WorkspaceTerminalWidget` and `WorkspaceTerminalControlBarView` backed by `TerminalSessionPool` to preserve live per-session PTY shells across tab, layout, and bottom-dock switches.
- Synchronizes terminal ANSI foreground/background palettes and fonts dynamically with active `DesignSystem` `ThemePalette` tokens.
- Provides interactive control bar actions for session status, buffer clearing, PTY restart, and external terminal launching.

## 2. Hard Invariants & Boundaries
- Sole target permitted to link `SwiftTerm` via `internal import SwiftTerm`; zero `SwiftTerm` or `AppKit` types escape package or public signatures.
- Decoupled from `Engine*` and `PlatformServices`: routes terminal lifecycle and process execution through `TerminalSessionPool.shared` and `AppEnvironmentContainer`.

## 3. State & Data Rules
- Retains pooled terminal view instances in `TerminalSessionPool.shared` keyed by active session ID from `ProjectsStore` and `AppWorkspaceContext`.
- Cleans up PTY instances on session deletion or `AppEnvironmentContainer.shutdown()`.

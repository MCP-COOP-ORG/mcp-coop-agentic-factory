---
id: "mod:feature-terminal"
entityType: "Module"
title: "Feature Terminal"
summary: "Integrated PTY login-shell terminal widget isolating SwiftTerm behind an idempotent session pool synchronized with DesignSystem themes."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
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
- Exports WorkspaceTerminalWidget backed by TerminalSessionPool to preserve live per-session PTY shells across tab and layout switches.
- Synchronizes terminal ANSI foreground/background palettes dynamically with active DesignSystem ThemePalette tokens.

## 2. Hard Invariants & Boundaries
- Sole target permitted to link SwiftTerm via internal import; zero SwiftTerm or AppKit types escape package signatures.

## 3. State & Data Rules
- Retains pooled terminal view instances keyed by active session ID from ProjectsStore.

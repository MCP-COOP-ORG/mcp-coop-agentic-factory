---
id: "mod:design-system.app-kit-bridges"
entityType: "Module"
title: "DesignSystem — App Kit Bridges"
summary: "Encapsulated cursor and native desktop interaction modifiers bridging AppKit pointer behavior cleanly into main-actor views."
layer: "Presentation"
status: "active"
updated_at: "2026-11-17"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["cursor-bridge", "pointer-interaction", "native-polish"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/PointerHoverBridge.swift"
test_files: []
relations: []
---
# DesignSystem — App Kit Bridges

Encapsulated cursor and native desktop interaction modifiers bridging AppKit pointer behavior cleanly into main-actor views.

## 1. Architectural Role
- Provides the reusable pointingHandCursor() view modifier for interactive controls outside system toolbar items.
- Isolates low-level native pointer/hover integration away from feature widgets while keeping heavy third-party NSViews inside their dedicated feature targets.

## 2. Hard Invariants & Boundaries
- Exposes clean view-modifier APIs only; never leaks raw AppKit views into cross-module domain or state contracts.

## 3. State & Data Rules
- Stateless view modifier wrapper delegating directly to native link pointer styles.

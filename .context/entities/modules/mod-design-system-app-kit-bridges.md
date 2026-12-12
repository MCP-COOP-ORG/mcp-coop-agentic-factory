---
id: "mod:design-system.app-kit-bridges"
entityType: "Module"
title: "DesignSystem — App Kit Bridges"
summary: "Encapsulated AppKit interaction bridges providing cursor hover styling, non-activating floating NSPanel menu hosts, and keyboard shortcut capture."
layer: "Presentation"
status: "active"
updated_at: "2026-12-12"
unit: "DesignSystem"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["cursor-bridge", "floating-panel", "native-polish"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/DSFloatingMenuBubbleSurface.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/DSFloatingMenuPanelBridge+Lifecycle.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/DSFloatingMenuPanelBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/DSKeyboardShortcutRecorder.swift"
  - "Packages/AgenticFactoryKit/Sources/DesignSystem/AppKitBridges/PointerHoverBridge.swift"
test_files: []
relations: []
---
# DesignSystem — App Kit Bridges

Encapsulated AppKit interaction bridges providing cursor hover styling and non-activating floating NSPanel menu/submenu hosts.

## 1. Architectural Role
- Provides `pointingHandCursor()`, `dsFloatingMenuPanel(...)`, and `DSKeyboardShortcutRecorder` + `DSKeyboardShortcutMapper` (capturing `NSEvent` `.keyDown` before `NSMenu`, mapping physical ANSI `keyCode` for RU/EN layout independence, and converting `KeyboardShortcutChord` to `SwiftUI.KeyboardShortcut`).
- Isolates AppKit windowing (`NSPanel`, per-slot `FloatingMenuPanelSlot` lifecycle, `.scrollWheel` pass-through blocking, screen-bounds clamping, smooth `NSAnimationContext` fade/morph) and `DSFloatingMenuBubbleSurface` (delegating Liquid Glass rendering directly to `.dsLiquidGlassSurface` with `hasMatteBacking: true` and `showsRimStroke: true`, zero duplicate `.glassEffect`) away from feature widgets without business-model coupling.

## 2. Hard Invariants & Boundaries
- Exposes pure SwiftUI APIs via `internal import AppKit` strictly inside `DSFloatingMenuPanelBridge` and `DSKeyboardShortcutRecorder`; never leaks AppKit types or `AnyView` across module boundaries.

## 3. State & Data Rules
- Each `FloatingMenuPanelSlot` independently tracks its applied `ThemePalette`, `Locale`, `LanguageManager`, and width to prevent primary/submenu theme desync, and auto-hides while removing local `.scrollWheel` monitors on parent window resign/detach; `DSKeyboardShortcutRecorder` tears down its `.keyDown` monitor and `didResignKeyNotification` observer on `Esc`, cancel, or view disappear.

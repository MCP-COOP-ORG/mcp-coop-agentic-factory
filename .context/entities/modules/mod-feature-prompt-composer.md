---
id: "module:feature.prompt-composer"
entityType: "Module"
title: "Features.PromptComposer — Standalone Agent Prompt Composer (Native AppKit NSTextView/NSScrollView, Auto-Growing 100pt...180pt, Return/Shift+Return & Accessory Bar)"
layer: "Features"
status: "active"
valid_from: "2026-10-30"
updated_at: "2026-10-30"
superseded_by: null
tags: ["macos", "swift", "swiftui", "appkit", "prompt-composer", "nstextview", "nsscrollview", "auto-growing", "view-model", "observable"]
source_files:
  - "agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptNativeTextEditor.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAccessoryBarView.swift"
  - "agentic-factoryTests/Features/PromptComposer/ViewModels/PromptComposerViewModelTests.swift"
  - "agentic-factoryUITests/Features/PromptComposer/PromptComposerUITests.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.PromptComposer` (`module:feature.prompt-composer`)

## Responsibility
Provides a standalone, self-contained AI agent prompt composer module (`Features/PromptComposer`) modeled after macOS desktop AI chat clients (ChatGPT, Claude, Cursor). It combines a top-aligned multi-line native AppKit text editor (`PromptNativeTextEditor`) and a bottom control bar (`PromptAccessoryBarView`) inside a bottom-pinned card (`PromptComposerView`) that starts at `100pt` (`workspacePromptMinHeight`), expands upward dynamically as lines are added up to `180pt` (`workspacePromptMaxHeight`), and enables native scrolling once content exceeds `180pt`.

## Public Surface & Key Types
* **`@Observable @MainActor final class PromptComposerViewModel`** ([`PromptComposerViewModel.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel.swift))
  * Manages `promptText: String`, `isFocused: Bool`, `measuredTextHeight: CGFloat`, and `canSendPrompt: Bool` (`true` when `promptText` contains at least one non-whitespace character).
  * Provides `focus()`, `unfocus()`, `updateMeasuredTextHeight(_:subpixelThreshold:)`, `submitPrompt()`, `triggerVoiceInput()`, `containerHeight(forMeasuredTextHeight:dimensions:)` (`100pt...180pt`), and `textEditorViewportHeight(forMeasuredTextHeight:dimensions:)`.
* **`struct PromptEditorMetrics: Sendable` & `struct PromptNativeTextEditor: NSViewRepresentable`** ([`PromptNativeTextEditor.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/PromptComposer/Components/PromptNativeTextEditor.swift))
  * Wraps custom AppKit `PromptAutoGrowingScrollView` (`NSScrollView`) + `PromptAutoGrowingTextView` (`NSTextView`) with `sizeThatFits(_:nsView:context:)` and `NSLayoutManager.usedRect(for:)` for zero-lag height growth on every keystroke and newline.
  * Handles keyboard commands natively via `NSTextViewDelegate.textView(_:doCommandBy:)`: `Return` submits the prompt (`onSubmit()`), `Shift + Return` / `Option + Return` inserts a newline (`\n`), and `Esc` resigns first responder.
  * Manages click-to-focus inside the card and click-outside-to-unfocus via a native AppKit local mouse monitor (`NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown)`), avoiding conflicting SwiftUI tap gestures.
* **`struct PromptAccessoryBarView<LeadingContent: View, TrailingContent: View>: View`** ([`PromptAccessoryBarView.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/PromptComposer/Components/PromptAccessoryBarView.swift))
  * Open-Closed bottom bar with `@ViewBuilder leadingContent` and `@ViewBuilder trailingContent` extension slots, keeping the voice input button (`AppSymbols.promptVoiceInput`) and circular send button (`PromptSendButton`, `AppSymbols.promptSend`) anchored to the bottom-right corner.
* **`struct PromptComposerView<LeadingAccessory: View, TrailingAccessory: View>: View`** ([`PromptComposerView.swift`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift))
  * Vertical `VStack` card combining `PromptNativeTextEditor` on top and `PromptAccessoryBarView` at the bottom, bounded by `workspacePromptMinHeight` (`100pt`) and `workspacePromptMaxHeight` (`180pt`).

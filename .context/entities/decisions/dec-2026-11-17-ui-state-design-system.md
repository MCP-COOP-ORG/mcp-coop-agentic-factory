---
id: "dec:2026-11-17.ui-state-design-system"
entityType: "DecisionLog"
title: "DesignSystem, Reactive Stores & Workbench UI Decisions"
summary: "Presentation and feature decisions governing zero-magic tokens, .plain controls, four-slot WorkbenchShell, PromptComposerStore isolation, and bilingual localization."
layer: "Presentation"
status: "active"
superseded_by: null
updated_at: "2026-11-29"
tags: ["design-tokens", "plain-controls", "observable-stores", "workbench-shell"]
decisions:
  - id: "DEC-2026-11-17-13"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-14"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-15"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-16"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-17"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-25-18"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-29-19"
    status: "active"
    superseded_by: null
relations: []
---

# DesignSystem, Reactive Stores & Workbench UI Decisions

Active presentation, state-management, and widget composition decisions owned by `sys-presentation`.

## `DEC-2026-11-17-13`: Zero-Magic Tokens, Validated `AppSymbols` & `24`-Slot `ThemePalette`
- **Why:** Scattered hex literals, raw font/spacing numbers, and local icon enums cause visual drift and break Light/WarmGraphite theme parity.
- **Decision:** Centralize `ThemePalette` (`24` semantic slots + `DSTone` mappers), numeric `DSSpacing`/`DSRadius`/`DSStroke`/`DSTypography` scales, KVO-based `SystemAppearanceObserver`, and the single `AppSymbols` registry inside `mod-design-system-tokens`.

## `DEC-2026-11-17-14`: Borderless `.plain` Primitives & `90%` Declarative UI / `10%` Isolated SDK Bridges
- **Why:** Default bordered Aqua controls break custom IDE chrome, while exposing `SwiftTerm` or `STTextView` globally slows incremental UI builds.
- **Decision:** Build all interactive atoms (`DSButton`, `DSTextField`, `DSTreeRow`, `TabbedCardContainer`) over `.buttonStyle(.plain)` + `.pointingHandCursor()`, and confine AppKit/SDK bridges strictly to leaf modules (`SwiftTerm` in `mod-feature-terminal`, `STTextView` in `mod-feature-source-control`).

## `DEC-2026-11-17-15`: Four-Slot `WorkbenchShell` & `@ViewBuilder` Cross-Feature Slot Inversion
- **Why:** Naming features after screen positions (`Sidebar`, `Inspector`) or importing sibling features horizontally (`FeatureChat -> FeatureSourceControl`) prevents layout redesigns.
- **Decision:** Mount position-independent semantic `Feature*` widgets into `WorkbenchShell`'s four slots via `WorkbenchRootView`, and inject cross-feature accessories (such as `WorkspaceCheckoutSelectorWidget` inside `PromptComposerWidget`) via `@ViewBuilder` slots in `mod-app-composition`.

## `DEC-2026-11-17-16`: `PromptComposerStore` Keystroke Isolation & Instant `.previewMock` Stores
- **Why:** Storing per-character prompt drafts inside `ChatSessionStore` invalidates the entire chat timeline `AttributeGraph` on every keystroke, and live actors slow down UI previews.
- **Decision:** Isolate input drafts, `/` and `@` autocomplete, and attachments inside `PromptComposerStore` separate from `ChatSessionStore`, and provide deterministic `.previewMock` seeds across all `8` `@Observable` stores in `mod-presentation-state`.

## `DEC-2026-11-17-17`: Live `Bundle.module` Bilingual Localization & `AppAccessibilityIDs` Determinism
- **Why:** Process restarts on language switches hurt UX, and localized labels make `XCUITest` selectors brittle across English and Russian locales.
- **Decision:** Resolve `System`, `English`, and `Russian` `.lproj` bundles live from `Bundle.module` via `LanguageManager` (`100%` EN/RU parity in `Localizable.xcstrings`) and anchor every interactive control on `AppAccessibilityIDs.scopedID`.

## `DEC-2026-11-25-18`: Cohesive `OrchestrationSubStates`, Hydration Buffering & Reference-Counted Async Spinners
- **Why:** Flat 38-property store classes, unbuffered async session reloads (`S1 -> S2`), and unconditional `defer { isLoading = false }` resets caused cross-session prompt misrouting, dropped live events, and flickering loading indicators.
- **Decision:** Partition `OrchestrationStore` state into 4 cohesive `OrchestrationSubStates` structs, clear stale timeline state immediately via `prepareForSessionSwitch` while buffering live `S2` events in `pendingHydrationEvents` and routing `.submitCurrentPrompt(sessionID:)` explicitly, and track overlapping async calls via `activeLoadCount`/`activeBusyCount`.

## `DEC-2026-11-29-19`: Two-Entity Popover Taxonomy, Material SSOT & Four-Template Anatomy
- **Why:** Separate `.glassEffect` recipes (`DSFloatingMenuBubbleSurface` hardcoded opacities, custom `TelemetryTurnHoverTooltipView` capsule), an uncontained `BrowserSecurityAuditPopover`, missing `accessibilityReduceTransparency` fallback, and divergent inspector headers created visual inconsistency across 26 transient overlays and risked `glass-on-glass` GPU overdraw on macOS 26 Tahoe.
- **Decision:** Standardize all transient popovers and floating overlays onto two entities—`DSPopover` (native `.popover` + `DSPopoverContainer(surface: .nativeGlass)`) and `DSFloatingSurface` (`DSPopoverContainer(surface: .floatingGlass | .floatingCapsule)` + `NonActivatingMenuPanel`)—backed by `.dsLiquidGlassSurface` as the single Material SSOT (with `accessibilityReduceTransparency` opaque `surfaceElevated` fallback and optional `hasMatteBacking`/`showsRimStroke`), forbid direct `.glassEffect` calls in `Feature*`, and unify internal anatomy around four templates (`Selector`, `Inspector/Passport` with `DSPopoverHeader`, `Confirm` via `DSDestructiveConfirmIconButton`, and `Hover/Preview`).

---
id: "mod:feature-orchestration.context"
entityType: "Module"
title: "FeatureOrchestration — Context"
summary: "Interactive Context Graph Mission Map canvas with SIMD2 Barnes-Hut/Collide/Radial physics, 3 lenses, hover/click progressive disclosure, and live query_context radar."
layer: "Features"
status: "active"
updated_at: "2026-11-21"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["context-mission-map", "force-graph-canvas", "progressive-disclosure"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphBottomControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasRenderer.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphFilterPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphHoverTooltipView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphLayoutEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphNodePopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphWidget.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/ContextGraphLayoutEngineTests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-context-graph-v3]]"
  - type: "USES"
    target: "[[con-context-graph-mission-map]]"
---
# FeatureOrchestration — Context

Interactive `@MainActor` visualization of the `.context/` v3.0 knowledge graph built on a zero-dependency SIMD2 Barnes-Hut + Spring + Collide + Radial layout engine and native SwiftUI Canvas over `theme.surfaceContent`.

## 1. Architectural Role
- Renders the interactive graph canvas with directed arrowheads, 3 informational lenses (`Architecture`, `Tokens`, `Health & Live`), LOD label fading (`24`-char truncation, hidden under focused nodes), persistent node pinning, `NSCursor.pointingHand` node hover, smooth `Fly-to-Node` camera transitions, and `0%` idle CPU after convergence.
- Implements progressive disclosure via a debounced `DSBubbleTooltipSurface` Liquid Glass hover tooltip (token + slice-token badges), a native `.popover` Node Passport (full non-truncating summary, boundary/TechStack chips, validation issues, file-grouped AST `#L` anchors with middle-truncated paths, clickable relations, `.chromeless` `Pin`/`Close`, `Open in Obsidian`, `Local Focus`, `@Mention`), and a bottom-right control bar.

## 2. Hard Invariants & Boundaries
- Zero `Engine*` or `PlatformServices` imports; delegates Obsidian opening to `OrchestrationStore`, `ContextGraphMode` toggling to `SettingsStore`, and `@Mention` insertion to `PromptComposerStore`.
- Uses `100%` `DesignSystem` tokens (`ThemePalette`, `DSIconButton`, `DSPopoverContainer`, `AppSymbols`, EN/RU `AppStrings.ContextGraph`) with zero hardcoded colors or strings.

## 3. State & Data Rules
- Owns ephemeral viewport camera, hover debounce, selection, and local pin coordinates; reads immutable `ContextGraphProjectedScene` and live `query_context` radar activity from `OrchestrationStore`.

---
id: "mod:feature-orchestration.context"
entityType: "Module"
title: "FeatureOrchestration — Context"
summary: "Interactive Context Graph Mission Map canvas with SIMD2 Barnes-Hut/Collide/Radial physics, 3 lenses, matte ambient-shadow nodes, Animatable camera, trackpad scroll monitor, and two-level controls."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["context-mission-map", "force-graph-canvas", "progressive-disclosure"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasMiniBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasRenderer+Nodes.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasRenderer.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphCanvasView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphFilterPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphFooterControlBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphHoverTooltipView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphLayoutEngine+Physics.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphLayoutEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphNodePopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphScrollWheelMonitor.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphSteeringSelectorView.swift"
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
- Renders the interactive graph canvas (`ContextGraphCanvasRenderer` + `ContextGraphCanvasRenderer+Nodes`) with matte ambient-shadow nodes, semantic `ContextNodeAccessMode` steering rings, `Health & Live` active actor and handoff touch badges, directed arrowheads, 3 lenses (`Architecture`, `Tokens`, `Health & Live`), LOD label fading (`24`-char truncation), persistent pinning, `Animatable` camera transitions (`AnimatedContextGraphCanvas`), and a bounded `NSViewRepresentable` scroll-wheel monitor (`ContextGraphScrollWheelMonitor`).
- Implements progressive disclosure via a debounced liquid glass `DSPopoverContainer` hover tooltip, a native `.popover` Node Passport (`ContextGraphSteeringSelectorView` for `Default`/`Write`/`Read`/`Freeze`, `Open in Obsidian`, `Local Focus`, `@Mention`), a floating camera mini-bar (`ContextGraphCanvasMiniBarView`: `Zoom Out`, `Fit`, `Zoom In`), and a trailing card-footer bar (`ContextGraphFooterControlBarView`: Lens, Filter, Issues, Depth `1..4`/`All`, `Reset & Refresh`).

## 2. Hard Invariants & Boundaries
- Zero `Engine*`, `PlatformServices`, or `SettingsStore` imports; delegates Obsidian opening and graph refresh/reset to `OrchestrationStore` and `@Mention` insertion to `PromptComposerStore`.
- Uses `100%` `DesignSystem` tokens (`ThemePalette`, `.ds(.bare)`, `DSPopoverContainer`, `AppSymbols`, EN/RU `AppStrings.ContextGraph`) with zero hardcoded colors or strings; scroll monitoring is strictly gated to visible `bounds` in the active key window.

## 3. State & Data Rules
- Owns ephemeral viewport camera, hover debounce, selection, and local pin coordinates, resetting them cleanly on `OrchestrationStore.contextGraphViewportResetToken` changes.
- Reads immutable `ContextGraphProjectedScene` (including `hasCriticalErrors`, `defaultMaxTreeDepth = 1` dimming, and `hasPopoverFiltersActive`) and live `query_context` radar state from `OrchestrationStore`.

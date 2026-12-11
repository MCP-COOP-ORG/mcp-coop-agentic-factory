---
id: "con:presentation.context-graph-mission-map"
entityType: "Contract"
title: "Context Graph Mission Map Interactive Visualization & Live Radar Contract"
summary: "Governs the interactive SIMD2 Barnes-Hut/Collide/Radial context graph canvas, 3 lenses, Liquid Glass hover/click progressive disclosure, live query_context radar, and debounced reactive sync."
layer: "Presentation"
status: "active"
updated_at: "2026-12-11"
tags: ["context-mission-map", "progressive-disclosure", "live-radar", "force-graph"]
relations: []
---
# Context Graph Mission Map Interactive Visualization & Live Radar Contract

Governs the interactive SIMD2 Barnes-Hut/Collide/Radial context graph canvas, 3 lenses, Liquid Glass hover/click progressive disclosure, live `query_context` radar, and debounced reactive sync.

## 1. Scope & Boundary
- Defines the presentation, projection, and runtime-binding contract shared across `mod-domain-value-objects`, `mod-presentation-state`, `mod-feature-orchestration-context`, `mod-design-system-app-kit-bridges`, and `mod-app-composition`.
- Keeps `FeatureOrchestration/Context` strictly decoupled from `Engine*` and `PlatformServices`: Obsidian deep links traverse `OrchestrationActionPort`, `@Mention` insertions traverse `PromptComposerStore`, and global `AgentContextGraphMode` remains exclusively in `SettingsStore` (removed from the graph UI).

## 2. Contract Guarantees
- **C1 (Zero-Dependency SIMD2 Physics & 0% Idle CPU):** `ContextGraphLayoutEngine` computes Barnes-Hut repulsion, Tier A/B springs, radius-aware collision forces, and `treeDepth` radial forces over flat `SIMD2<Double>` arrays with persistent `Pin/Unpin` fixation, halting its simulation task once `alpha < minAlpha`.
- **C2 (3 Informational Lenses, Hierarchical Sizing & Ambient-Matte Rendering):** Supports instant switching between `Architecture` (strictly monotonic `normalizedRadius` by `treeDepth`: `0 > 1 > 2 > 3 > 4+`, independent of `degree`), `Tokens` (Turn-0 `treeDepth <= 2` rings and `Turn-0 / Total` budget), and `Health & Live` (validation halos, `untracked` warnings, and agent access pulses). Nodes render as clean matte circles with centered ambient shadows and subtle rim strokes using `ThemePalette`, truncating titles to `24` chars.
- **C3 (Native Liquid Glass Progressive Disclosure & Smooth Camera):** Hovering a node (`~200 ms` debounce, `NSCursor.pointingHand`) renders a liquid glass `DSPopoverContainer` with a centered Bezier tail; clicking anchors a native macOS `.popover(attachmentAnchor:)` Node Passport with full `summaryText`, file-grouped AST `#L` anchors, clickable `Fly-to-Node` relations, `.chromeless` `Pin`/`Close` controls, `Open in Obsidian`, `Local Focus`, and `@Mention`. Camera transitions (`+`/`-`/`Fit`/`Fly-to-Node`) animate via `Animatable`, and trackpad/wheel pan/zoom stays scoped to the visible key-window canvas bounds.
- **C4 (Two-Level Controls & Depth Dimming SSOT):** Splits controls into a floating bottom-right camera capsule (`ContextGraphCanvasMiniBarView`: `Zoom Out`, `Fit`, `Zoom In`) and a trailing `TabbedCardContainer.bottomBar` footer (`ContextGraphFooterControlBarView`: semantic-tone Lens picker, Filter popover with `hasPopoverFiltersActive` dot, 1-click Issues toggle backed by `projectedContextGraph.hasCriticalErrors`, `.ds(.bare)` Depth selector `All` graph icon + `1 2 3 4` defaulting to `maxTreeDepth = 1` with non-interactive/label-hidden dimmed nodes and 100%-opaque active nodes overridden only by active actor scope, and unified `Reset & Refresh` resetting lens, filters, focus, pins/selection, and camera).
- **C5 (Ephemeral Live Radar & Debounced Auto-Rescan):** `query_context` calls emit ephemeral pulses via `AgentEventBus.subscribeContextQueryPulses()` (`0` JSONL writes) that pulse nodes/edges and increment session hit counts, while `.fileChanged`, file reverts, rollbacks with file revert, and `Scratch -> Project` promotions trigger `@concurrent` `.context/` rescans.
- **C6 (Bidirectional Visual Steering & Live Blast-Radius Overlay):** Node Passport embeds `ContextGraphSteeringSelectorView` (`Default`/`Write`/`Read`/`Freeze`) mutating session-scoped `AppWorkspaceContext.steeringScopeBySessionID` strictly via `WorkbenchEventDispatcher`; the canvas renders semantic steering rings and `Health & Live` active-actor/handoff touch badges (`ContextGraphNodeSteeringOverlay`), `PromptComposerSteeringBarView` reflects active scope with 1-click `Clear`, and turns enforce boundaries in `EngineRuntime` + subagents via tail `<mission_steering_scope>` XML without mutating `pinnedSystemPrompt`.

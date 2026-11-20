---
id: "con:presentation.context-graph-mission-map"
entityType: "Contract"
title: "Context Graph Mission Map Interactive Visualization & Live Radar Contract"
summary: "Governs the interactive SIMD2 Barnes-Hut/Collide/Radial context graph canvas, 3 lenses, Liquid Glass hover/click progressive disclosure, live query_context radar, and debounced reactive sync."
layer: "Presentation"
status: "active"
updated_at: "2026-11-20"
tags: ["context-mission-map", "progressive-disclosure", "live-radar", "force-graph"]
relations: []
---
# Context Graph Mission Map Interactive Visualization & Live Radar Contract

Governs the interactive SIMD2 Barnes-Hut/Collide/Radial context graph canvas, 3 lenses, Liquid Glass hover/click progressive disclosure, live `query_context` radar, and debounced reactive sync.

## 1. Scope & Boundary
- Defines the presentation, projection, and runtime-binding contract shared across `mod-domain-value-objects`, `mod-presentation-state`, `mod-feature-orchestration-context`, `mod-design-system-app-kit-bridges`, and `mod-app-composition`.
- Keeps `FeatureOrchestration/Context` strictly decoupled from `Engine*` and `PlatformServices`: Obsidian deep links traverse `OrchestrationActionPort`, `ContextGraphMode` toggles traverse `SettingsStore`, and `@Mention` insertions traverse `PromptComposerStore`.

## 2. Contract Guarantees
- **C1 (Zero-Dependency SIMD2 Physics & 0% Idle CPU):** `ContextGraphLayoutEngine` computes Barnes-Hut repulsion, Tier A/B springs, radius-aware `CollideForce`, and `treeDepth` `RadialForce` over flat `SIMD2<Double>` arrays with persistent `Pin/Unpin` fixation, halting its simulation task once `alpha < minAlpha`.
- **C2 (3 Informational Lenses & LOD Clarity):** Supports instant switching between `Architecture`, `Tokens` (Turn-0 `treeDepth <= 2` rings and `Turn-0 / Total` budget), and `Health & Live` (validation halos, `untracked` warnings, and agent access pulses), truncating canvas titles to `24` chars and hiding labels under focused nodes or zoomed-out macro views.
- **C3 (Native Liquid Glass Progressive Disclosure):** Hovering a node (`~200 ms` debounce, `NSCursor.pointingHand`) renders `DSBubbleTooltipSurface` with a centered Bezier tail showing `markdownTokens` and `querySliceTokens`; clicking anchors a native macOS `.popover(attachmentAnchor:)` Node Passport with full non-truncating `summaryText`, file-grouped AST `#L` anchors (`.truncationMode(.middle)`), clickable `Fly-to-Node` relations, `.chromeless` `Pin`/`Close` controls, `Open in Obsidian`, `Local Focus`, and `@Mention`.
- **C4 (Bottom-Right Control Bar & Filter Consistency):** Anchors lens selection (`DSChip` + `DSPopoverOptionRow`), filter popover (`DSTextField`, `DSToggle`, entity/depth/subagent scope), `.chromeless` `Zoom`/`Fit`/`Refresh` buttons, and `ContextGraphMode` toggle over `theme.surfaceContent`.
- **C5 (Ephemeral Live Radar & Debounced Auto-Rescan):** `query_context` calls emit ephemeral pulses via `AgentEventBus.subscribeContextQueryPulses()` (`0` JSONL writes) that pulse nodes/edges and increment session hit counts, while `.fileChanged`, reverts, rollbacks, `Scratch -> Project` promotions, and terminal activity trigger debounced `@concurrent` `.context/` rescans.

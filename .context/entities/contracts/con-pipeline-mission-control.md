---
id: "con:presentation-state.pipeline-mission-control"
entityType: "Contract"
title: "Pipeline Mission Control Dashboard Contract"
summary: "Defines the fixed 3-tier Pipeline Mission Control view ([MA] orchestrator card, scrollable 4-column subagent grid with Pin and Drag-and-Drop, and 3 cognitive model slots) with live activity telemetry and session-scoped persistence."
layer: "Presentation"
status: "active"
updated_at: "2026-11-30"
tags: ["pipeline-mission-control", "subagent-grid", "cognitive-slots", "live-activity"]
relations: []
---
# Pipeline Mission Control Dashboard Contract

Defines the fixed 3-tier Pipeline Mission Control view (`[MA]` orchestrator card, scrollable 3-column subagent grid with `Pin` and `Drag & Drop`, and 3 cognitive model slots) with live activity telemetry and session-scoped persistence.

## 1. Scope & Boundary
- Governs the `Pipeline` tab inside `FeatureOrchestration` (`5` cohesive views) backed by `OrchestrationStore` (`OrchestrationStore+Pipeline.swift`), `SettingsStore`, `DesignSystem`, and `Domain` value objects (`PipelineMissionControlModels.swift`).
- Enforces strict UI/Engine decoupling: `Pipeline` serves strictly as an operational monitoring and routing console without subagent chat switching or per-subagent harness configuration, delegating persistence and cascade stop exclusively through `OrchestrationActionPort` with `@concurrent` background execution in `AppComposition`.

## 2. Contract Guarantees
- **C1 (Fixed 3-Tier Layout & Transparent Backdrop):** Renders a fixed top `[MA] Orchestrator` full-width card, an independently scrollable center 4-column `LazyVGrid` scalable to ~40 subagents with edge scroll fade, and a fixed bottom horizontal row of 3 cognitive modules (`[THK]`, `[DEC]`, `[EXC]`) separated by clean `DSSpacing` gaps over a transparent (`Color.clear`) backdrop.
- **C2 (Main Orchestrator Controls & Live Harness Chips):** Displays `[MA]` with a unified `DSActivityRing` showing active working subagent count, a live `Loop / Graph` engineering mode switcher backed by `SettingsStore`, a contextual cascading `Stop` button visible only while active, and 4 interactive summary chips (`Skills`, `Rules`, `Hooks`, `MCP`) that highlight on live hook/MCP activity and open popovers listing active items with `Local` / `Global` badges and source paths.
- **C3 (Subagent Grid Pinning, Drag-and-Drop & Zero-Jump Actions):** Delegates deterministic ordering to pure `nonisolated` `PipelineSubagentGridOrderEngine` (`Pinned` cells always precede `Unpinned` cells; `Drag & Drop` reorders strictly within each group and persists `SessionTileListSnapshot` per session); each compact cell includes a left `gripDots` handle, `Pin` toggle, localized lifecycle status, live `DSActivityRing`, Zero-Jump hover action (`Stop` only in `.working`, `Sleep` only in `.standby`/`.stopped`), and a click-triggered inspector popover showing brief, touched files, declarative `SystemHarnessAgentRoleSpec` permissions, `.context/` scope, and warm memory footprint.
- **C4 (Cognitive Model Slots, Icons & Session-Scoped Persistence):** Renders `Thinking`, `Decision`, and `Execution` tiles with SF Symbol circle badges (`AppSymbols.cognitiveNodeSymbol(for:)`) and full localized titles in popovers without `[THK]`/`[DEC]`/`[EXC]` abbreviations; highlights active slots live without concentric rings, displays a compact monospace numeric metrics line (`PipelineModelQuickMetrics`), prioritizes `Cooldown Xs` and `Fallback` trailing badges ahead of `Override` / `+N`, persists slot selection and fallback ordering strictly per-session in `manifest.json` (applied at turn time via `LLMModelCatalogConfiguration.applyingSessionOverrides`, never mutating `models.json`), supports reset-to-auto-selection, strictly isolates `Decision` from generative `Default` substitution, and persists explicit empty `[]` chains honestly without hidden fallback.

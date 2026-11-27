---
id: "con:presentation.telemetry-observatory"
entityType: "Contract"
title: "Telemetry Observatory 3-Zone Visualization, Honest Model Metadata & Quota Rings Contract"
summary: "Governs the 3-zone Swift Charts Telemetry Observatory: flush-left 14pt stacked turns with independent Summary, per-segment hover pill vs side click popover, Apple Health model rings with Pin/Drag-and-Drop, honest em-dash metadata bridge, and Harness metrics."
layer: "Presentation"
status: "active"
updated_at: "2026-11-27"
tags: ["telemetry-observatory", "swift-charts", "quota-rings", "harness-metrics"]
relations: []
---
# Telemetry Observatory 3-Zone Visualization, Honest Model Metadata & Quota Rings Contract

Governs the 3-zone `Swift Charts` Telemetry Observatory shared across `mod-domain-value-objects`, `mod-domain-entities`, `mod-engine-runtime`, `mod-engine-sandbox`, `mod-presentation-state`, `mod-design-system`, `mod-feature-orchestration-telemetry`, and `mod-app-composition`.

## 1. Scope & Boundary
- Defines the presentation, projection, honest model-metadata bridge, and ephemeral HTTP rate-limit contract for the `.telemetry` tab of `OrchestrationDeckWidget`.
- Keeps `FeatureOrchestration/Telemetry`, `PresentationState`, and `DesignSystem` strictly decoupled from `Engine*` and `PlatformServices`, isolating `internal import Charts` inside the UI telemetry module with zero external SPM packages.

## 2. Contract Guarantees
- **C1 (Zero-Hardcode Model Metadata Bridge & Honest Em-Dash Fallback):** `LLMModelDescriptor.telemetryMetadata` (`LLMModelTelemetryMetadata?`, decoded via `decodeIfPresent`) is the sole source of truth for model-specific context windows, `RPM`/`TPM`/`RPD` quotas, and USD pricing. Unconfigured pricing or legacy `JSONL` steps lacking `tool_duration_ms` / `tool_failures_count` render a stable em-dash (`—`) without layout shifts or fabricated numbers; cache savings in `$` reflect only actual `cacheReadInputTokens`.
- **C2 (3-Zone Zero-Scroll Layout & Honest Zero State):** Renders 3 compact vertical zones (`chartHeight = 138pt`, `modelCardHeight = 62pt`, equal-height bottom deck) fitting standard `1200x760` windows without vertical scrolling until a turn trace expands. Fresh sessions display truthful zeroed metrics and bound slot models instead of a blank empty-state placeholder.
- **C3 (Flush-Left 14pt Split Chart, Per-Segment Hover Pill & Side Click Popover):** Turn bars (`14pt` wide, `3pt` horizontal padding, `20pt` slot step) anchor flush-left across full-width Y gridlines with an independent-axis `Summary` bar on the right (`Agents` / `Models` toggle with fixed `18pt` legend height and `DSTelemetryPalette` 8-color Light/Dark series). Hovering any colored sub-segment tracks cursor coordinates to float a compact Liquid Glass `Capsule` pill above the pointer; clicking opens a side-anchored native `.popover` (`DSPopoverContainer(surface: .nativeGlass)`) without covering the bar and reveals the `[THK]/[DEC]/[EXC]` step trace below.
- **C4 (Adaptive 2–3 Concentric Model Rings, Quota Breakdown Popover & Model Filter):** `DSConcentricRingsView` renders adaptive 2–3 rings: outer bottleneck ring (`min remaining %` across Live HTTP / user `RPM`/`TPM`/`RPD` -> configured `contextWindowTokens` -> truthful `Session Share %`), optional middle `Context Window` remaining ring (shown only when both quota and context are configured, never duplicating), and inner `Cache Hit %` ring. Clicking a card filters all 3 bottom analytics cards and dims non-matching chart segments while preserving Pin/D&D (`TelemetryModelOrderEngine`); the trailing details icon opens `TelemetryModelQuotaPopoverView` displaying `RPM`/`TPM`/`RPD` progress bars, `Context Window`, `Cache Hit %`, session cost `$`, and a manual `Reset RPD` action (`TelemetryActionPort.resetModelDailyQuota`).
- **C5 (Harness & AAIF/OTel GenAI Execution Analytics):** Bottom deck presents 3 equal-height cards: `Tokens & Harness` (`Total`, `Cost`, `Saved $`, `Burn/Turn`, `System Prompt` tokens + `%`, `Harness Tools` emitted/declared, `[THK]/[DEC]/[EXC]` split), `Caching & Prefix Health` (`Server Cache Hit %`, `Pinned`, `Hot/Cold`, `Cache Bust` reasons, 5 contours), and `Execution & Reliability` (`Steps / Ops`, `Steps/Turn`, `TTFT` avg/P95, `tok/s`, `LLM vs Tools`, `Tool Success %`, `Failover / Err / Undo`).
- **C6 (Ephemeral Live Quota Stream, Persistent UTC RPD & Harness Enforcement):** HTTP rate-limit headers (`x-ratelimit-*`, `anthropic-ratelimit-*`, `retry-after`) and local per-model `RPM`/`TPM`/`RPD` snapshots stream through `AgentEventBus.subscribeModelRateLimits()` while `ModelDailyQuotaStore` persists daily `RPD` counters with automatic `00:00 UTC` rollover (`0o600` JSON under `~/.mcp-coop/telemetry/daily-model-quotas.json`). Configured per-model `RPM`/`TPM`/`RPD` limits enforce pacing, rotation, and `100% RPD` instant fallback (or clean `.llmDailyQuotaExhausted` stop) even under global `.unlimited`, and configured `contextWindowTokens` triggers proactive `>80%` compaction in `CacheAwareContextCompactor`.

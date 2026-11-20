---
id: "mod:feature-orchestration.telemetry"
entityType: "Module"
title: "FeatureOrchestration — Telemetry"
summary: "Session token telemetry and 5-contour KV-cache efficiency dashboard for the active orchestration workspace."
layer: "Features"
status: "active"
updated_at: "2026-11-20"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["token-telemetry", "kv-cache-ui"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureOrchestration — Telemetry

`@MainActor` telemetry view visualizing session prompt/completion token usage, KV-cache hit ratios, and per-agent cost breakdowns.

## 1. Architectural Role
- Surfaces 5-contour KV-cache analytics and per-agent token consumption from `OrchestrationStore`.

## 2. Hard Invariants & Boundaries
- Zero `Engine*` imports; renders strictly through `DesignSystem` tokens, cards, badges, and EN/RU strings.

## 3. State & Data Rules
- Read-only projection over `OrchestrationStore.sessionTelemetry` and `telemetryByAgent`.

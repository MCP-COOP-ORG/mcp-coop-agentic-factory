---
id: "mod:feature-orchestration.telemetry"
entityType: "Module"
title: "FeatureOrchestration — Telemetry"
summary: "3-zone Swift Charts Telemetry Observatory: flush-left turn split bar with Summary, Apple Health model quota rings with Pin/Drag-and-Drop, Harness/cache/execution analytics, Quick A/B Guard card, and step trace."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["telemetry-observatory", "swift-charts", "quota-rings", "harness-metrics"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryABGuardCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryChartThemeMapper.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryModelQuotaPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryModelRingsRibbonView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryNestedBarLayout.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetrySessionAnalyticsDeckView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryTurnHoverTooltipView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryTurnStepsTraceView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView+Summary.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-telemetry-observatory]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
---
# FeatureOrchestration — Telemetry

`@MainActor` 3-zone `Swift Charts` Telemetry Observatory visualizing per-turn agent/model token consumption, Apple Health model rings, Harness/KV-cache analytics, and `Thinking`/`Decision`/`Execution` step traces.

## 1. Architectural Role
- Renders the flush-left `14pt` overlapping `N+1` (`Total` + real-Y series) `RectangleMark` turn chart + independent `Summary` column with per-layer cursor hover pills, click-to-filter turn selection (`Summary` click-to-clear), and contextual `.bare` reset buttons in the chart header and model ribbon.
- Renders the horizontal `Pin`/`Drag & Drop` model ring ribbon (`DSConcentricRingsView`), equal-height bottom analytics cards (`Tokens & Harness`, `Caching & Prefix Health`, `Execution & Reliability`), `TelemetryABGuardCardView` (quick A/B regression delta, baseline promotion, and quiet ambient drift badge), and conditional turn step trace.

## 2. Hard Invariants & Boundaries
- Zero `Engine*` imports; isolates `internal import Charts` locally and consumes `100%` `DesignSystem` tokens (`DSTelemetryPalette`, `AppSymbols`, EN/RU `AppStrings`) with honest `—` fallbacks for unconfigured metadata.

## 3. State & Data Rules
- Pure projection over `OrchestrationStore.telemetryObservatory` (`TelemetryObservatoryProjectionEngine`), forwarding mode toggles, turn/model filters, and model `Pin`/`Drag & Drop` mutations back to `OrchestrationStore`.

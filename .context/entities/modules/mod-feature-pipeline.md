---
id: "module:feature.pipeline"
entityType: "Module"
title: "Pipeline Workspace Column"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "pipeline", "workspace"]
source_files:
  - "agentic-factory/Features/Pipeline/ViewModels/PipelineViewModel.swift"
  - "agentic-factory/Features/Pipeline/Views/PipelineView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.Pipeline` (`module:feature.pipeline`)

## Responsibility
Self-contained feature module for the 30% (`minWidth: 200pt`) Pipeline workspace column (`PipelineView` and `PipelineViewModel`), decoupled from `Features/Detail` to prevent God-Object growth as pipeline stages and agent statuses are added.

## Key Types
* [`PipelineViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Pipeline/ViewModels/PipelineViewModel.swift#L12-L21) — Manages pipeline state and localized persistent header (`AppStrings.detailPipelineTitle`: `"Pipeline"` / `"Пайплайн"`).
* [`PipelineView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Pipeline/Views/PipelineView.swift#L12-L42) — Renders the centered pipeline header (`detailPipelineTitle`) and the vertically expanding surface card container (`AppSurfaceCardView(surfaceColor: theme.surfaceSidebar, expandsVertically: true)`).

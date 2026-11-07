---
id: "module:feature.agent-logs"
entityType: "Module"
title: "Inspector Logs Stream Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-07"
superseded_by: null
tags: ["inspector-logs", "newest-first", "actor-badges", "log-level-filter"]
source_files:
  - "agentic-factory/Features/AgentLogs/Models/AgentLogsSortCriteria.swift"
  - "agentic-factory/Features/AgentLogs/ViewModels/AgentLogsViewModel.swift"
  - "agentic-factory/Features/AgentLogs/Views/AgentLogsView.swift"
  - "agentic-factory/Features/AgentLogs/Components/AgentLogRowView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Inspector Logs Stream Feature (`module:feature.agent-logs`)

> Powers the Inspector `Logs` tab, streaming newest-first runtime telemetry entries with actor badges (`[MA]`, `[SA-N]`) and severity level filtering.

## 1. Architectural Responsibility
- Implements the isolated `Features` module for the first Inspector tab (`Logs`) without coupling to sibling Inspector or Workspace features.
- Orders runtime telemetry newest-first (`appendEntry` inserts at index `0`) so the latest agent events are immediately visible without vertical scrolling.
- Enforces an honest empty runtime baseline (`0` hardcoded sample logs in production) and filters entries by severity (`Success`, `Info`, `Warning`, `Error`).

## 2. Key Subsystems & Types
- **`AgentLogsViewModel`** — `@MainActor @Observable` view model managing newest-first `AgentLogEntry` records and delegating sort/filter state to `InspectorTabFeatureViewModel<AgentLogLevel>`.
- **`AgentLogsSortCriteria`** — Conforms `AgentLogLevel` to `InspectorSortCriterion`, mapping each severity level to semantic status icons and localized titles.
- **`AgentLogsView`** — Composes `InspectorTabScaffoldView` and `InspectorItemStreamListView` with dynamic top and bottom scroll edge fade masks.
- **`AgentLogRowView`** — Renders `[MA]:` and `[SA-N]:` actor badges with semantic status borders, hover text promotion, and overflow-only tooltips via `AppTruncatedTextView`.

## 3. Graph Relations
- **Implements / Exposes:** [[con-session-workspace-inspector-persistence]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]
